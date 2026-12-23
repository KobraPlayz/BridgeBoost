import CryptoKit
import Foundation

enum PatchEngineError: LocalizedError {
    case payloadMissing(String)
    case gameRunning(String)
    case prerequisiteMissing(String)
    case commandFailed(String, Int32)

    var errorDescription: String? {
        switch self {
        case .payloadMissing(let detail):
            return "Bundled Payload is missing: \(detail)"
        case .gameRunning(let title):
            return "\(title) appears to be running. Quit the game completely first."
        case .prerequisiteMissing(let detail):
            return detail
        case .commandFailed(let cmd, let code):
            return "\(cmd) failed with exit status \(code)."
        }
    }
}

actor PatchEngine {
    typealias Logger = @Sendable (String) -> Void

    /// Bump only when launch scripts, run-base derivation, ntdll-arc patching, or runtime layout change.
    /// UI-only app updates should leave this unchanged so games are not needlessly flagged "Update Available".
    nonisolated static let patchRevision = "1.1.0"
    /// Earlier stamps whose generated tool scripts/layout are identical to `patchRevision`.
    nonisolated static let compatiblePatchRevisions: Set<String> = ["1.1.0"]

    nonisolated static func resolvePayloadURL() -> URL? {
        let fm = FileManager.default
        if let bundleRes = Bundle.main.resourceURL?.appendingPathComponent("Payload", isDirectory: true),
           fm.fileExists(atPath: bundleRes.appendingPathComponent("runtime_loader").path) {
            return bundleRes
        }
        return nil
    }

    func installOrUpdate(
        profile: GameProfile,
        options: RuntimeOptions,
        autoApplySafeDefaults: Bool = false,
        supportsRaytracing: Bool = false,
        log: @escaping Logger
    ) async throws {
        if SystemInspector.isProfileRunning(profile) {
            throw PatchEngineError.gameRunning(profile.title)
        }
        guard let payload = Self.resolvePayloadURL() else {
            throw PatchEngineError.payloadMissing("Bundle.main/Contents/Resources/Payload")
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: profile.stockBridgeplayRunnerURL.appendingPathComponent("lib/wine/x86_64-unix/ntdll.so").path) else {
            throw PatchEngineError.prerequisiteMissing("Stock Bridgeplay runner not found at \(profile.stockBridgeplayRunnerURL.path)")
        }
        guard fm.fileExists(atPath: profile.stockBridgeplayRunURL.path) else {
            throw PatchEngineError.prerequisiteMissing("Stock Bridgeplay compatibility tool run script not found at \(profile.stockBridgeplayRunURL.path)")
        }

        let ntdllUnixURL = profile.stockBridgeplayRunnerURL.appendingPathComponent("lib/wine/x86_64-unix/ntdll.so")
        let stockUUID = Self.readMachOUUID(url: ntdllUnixURL)
        guard let stockUUID, Self.supportedNtdllUUIDs.contains(stockUUID) else {
            throw PatchEngineError.prerequisiteMissing(
                "Unsupported Bridgeplay WineCX build: ntdll.so UUID (\(stockUUID ?? "unknown")) is not recognized by this version of BridgeBoost. Check for a BridgeBoost update before installing."
            )
        }

        try fm.createDirectory(at: profile.compatRootURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: profile.steamDataURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: profile.compatToolsRootURL, withIntermediateDirectories: true)

        Self.cleanupStaleStageAndBackupDirs(in: profile.compatRootURL)
        Self.cleanupStaleStageAndBackupDirs(in: profile.compatToolsRootURL)

        let stageDir = profile.compatRootURL.appendingPathComponent(".bridgeboost-runtime-stage.\(UUID().uuidString.prefix(8))", isDirectory: true)
        // Stage the Steam tool outside compatibilitytools.d so Steam never indexes an incomplete tool if interrupted.
        let toolStageDir = profile.compatRootURL.appendingPathComponent(".bridgeboost-tool-stage.\(UUID().uuidString.prefix(8))", isDirectory: true)
        defer {
            try? fm.removeItem(at: stageDir)
            try? fm.removeItem(at: toolStageDir)
        }

        try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: toolStageDir, withIntermediateDirectories: true)

        let stagedCrossOver = stageDir.appendingPathComponent("CrossOver", isDirectory: true)
        log("Cloning stock Bridgeplay WineCX 11.17 runtime into staging...")
        do {
            try await runProcess("/bin/cp", ["-cR", profile.stockBridgeplayRunnerURL.path, stagedCrossOver.path], log: log)
        } catch {
            log("APFS clone failed; falling back to ditto...")
            try? fm.removeItem(at: stagedCrossOver)
            try await runProcess("/usr/bin/ditto", [profile.stockBridgeplayRunnerURL.path, stagedCrossOver.path], log: log)
        }

        let wineUnix = stagedCrossOver.appendingPathComponent("lib/wine/x86_64-unix", isDirectory: true)
        let wineWin = stagedCrossOver.appendingPathComponent("lib/wine/x86_64-windows", isDirectory: true)

        // Preserve original Wine loader as wine-nt-original and sign with entitlements.
        let stagedWine = wineUnix.appendingPathComponent("wine")
        let wineNtOrig = wineUnix.appendingPathComponent("wine-nt-original")
        let wineNtTmp = wineUnix.appendingPathComponent("wine-nt-original.tmp")
        try? fm.removeItem(at: wineNtTmp)
        try? fm.removeItem(at: wineNtOrig)
        try copyChecked(from: stagedWine, to: wineNtTmp)
        try fm.removeItem(at: stagedWine)
        try fm.moveItem(at: wineNtTmp, to: wineNtOrig)
        try await runProcess("/bin/chmod", ["755", wineNtOrig.path], log: log)

        let entitlements = payload.appendingPathComponent("wine-entitlements.plist")
        guard fm.fileExists(atPath: entitlements.path) else {
            throw PatchEngineError.payloadMissing("wine-entitlements.plist (\(entitlements.path))")
        }
        log("Signing wine-nt-original with Rosetta JIT entitlements...")
        try await runProcess("/usr/bin/codesign", [
            "--force", "--sign", "-",
            "--entitlements", entitlements.path,
            "-i", "com.notproton.launcher.\(profile.appID)",
            wineNtOrig.path
        ], log: log)

        // Install Wine entry shim, CPU loader/payload, regions helper, TLS sibling, and optional S12 skin curve.
        let payloadWine = payload.appendingPathComponent("wine")
        try copyChecked(from: payloadWine, to: stagedWine)
        try await runProcess("/bin/chmod", ["755", stagedWine.path], log: log)

        let arcNtDir = stagedCrossOver.appendingPathComponent("lib/arc-nt", isDirectory: true)
        let arcPreviewDir = stagedCrossOver.appendingPathComponent("lib/arc-preview", isDirectory: true)
        let skinDir = stagedCrossOver.appendingPathComponent("lib/finals-skin-curve", isDirectory: true)
        for dir in [arcNtDir, arcPreviewDir, skinDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let runtimeLoaderDst = arcNtDir.appendingPathComponent("runtime_loader")
        let x87Dst = arcNtDir.appendingPathComponent("libRuntimeRosettax87")
        try copyChecked(from: payload.appendingPathComponent("runtime_loader"), to: runtimeLoaderDst)
        try copyChecked(from: payload.appendingPathComponent("libRuntimeRosettax87"), to: x87Dst)
        try await runProcess("/bin/chmod", ["755", runtimeLoaderDst.path, x87Dst.path], log: log)

        let regionsDst = arcPreviewDir.appendingPathComponent("bridgeboost-regions.dylib")
        try copyChecked(from: payload.appendingPathComponent("bridgeboost-regions.dylib"), to: regionsDst)
        try await runProcess("/bin/chmod", ["755", regionsDst.path], log: log)

        let skinDylibDst = skinDir.appendingPathComponent("finals-skin-curve.dylib")
        let skinEnvDst = skinDir.appendingPathComponent("env.zsh")
        try copyChecked(from: payload.appendingPathComponent("finals-skin-curve/finals-skin-curve.dylib"), to: skinDylibDst)
        try copyChecked(from: payload.appendingPathComponent("finals-skin-curve/env.zsh"), to: skinEnvDst)
        try await runProcess("/bin/chmod", ["755", skinDylibDst.path], log: log)
        try await runProcess("/bin/chmod", ["644", skinEnvDst.path], log: log)

        let gstasfSrc = payload.appendingPathComponent("libgstasf.dylib")
        var gstasfDstToVerify: String?
        if fm.fileExists(atPath: gstasfSrc.path) {
            let gstPluginDir = stagedCrossOver.appendingPathComponent("lib/gstreamer-1.0", isDirectory: true)
            try fm.createDirectory(at: gstPluginDir, withIntermediateDirectories: true)
            let gstasfDst = gstPluginDir.appendingPathComponent("libgstasf.dylib")
            if fm.fileExists(atPath: gstasfDst.path) {
                try fm.removeItem(at: gstasfDst)
            }
            try copyChecked(from: gstasfSrc, to: gstasfDst)
            try await runProcess("/bin/chmod", ["755", gstasfDst.path], log: log)
            gstasfDstToVerify = gstasfDst.path
            log("Installed GStreamer ASF/WMV demuxer (lib/gstreamer-1.0/libgstasf.dylib) for WMV/ASF video playback.")
        }

        log("Generating process-scoped TLS sibling (ntdll-arc.dll)...")
        try Self.createPatchedNtdllArc(crossOverRoot: stagedCrossOver)
        try await runProcess("/bin/chmod", ["755", wineWin.appendingPathComponent("ntdll-arc.dll").path], log: log)

        for req in [
            ".notproton-msync",
            "lib/notproton-backends/d3dmetal.enabled",
            "lib/notproton-backends/nvapi-shim/x86_64-windows/nvapi64.dll",
            "lib/external/libd3dshared.dylib",
            "lib/external/D3DMetal.framework/D3DMetal"
        ] {
            let p = stagedCrossOver.appendingPathComponent(req).path
            if !fm.fileExists(atPath: p) {
                throw PatchEngineError.prerequisiteMissing("Expected Bridgeplay component missing: \(req)")
            }
        }

        // Clear quarantine flags copied from browser-downloaded bundles before verifying/activating.
        _ = await exitStatus("/usr/bin/xattr", ["-dr", "com.apple.quarantine", stageDir.path])

        // Verify code signatures cleanly (libRuntimeRosettax87 must stay unsigned).
        var signedPaths = [stagedWine.path, wineNtOrig.path, runtimeLoaderDst.path, regionsDst.path, skinDylibDst.path]
        if let gstasfDstToVerify {
            signedPaths.append(gstasfDstToVerify)
        }
        for signedPath in signedPaths {
            try await runProcess("/usr/bin/codesign", ["--verify", signedPath], log: log)
        }

        log("Deriving run-base dynamically from installed Bridgeplay Steam tool...")
        let stagedRunBase = toolStageDir.appendingPathComponent("run-base")
        try Self.deriveRunBase(
            stockRunURL: profile.stockBridgeplayRunURL,
            destURL: stagedRunBase,
            isolatedCrossOverShellExpr: profile.isolatedCrossOverShellExpr,
            launcherSuffix: profile.launcherSuffix
        )

        var effectiveOptions = options
        if !supportsRaytracing {
            effectiveOptions.enableDXR = false
        }
        let stagedLaunchScript = toolStageDir.appendingPathComponent("bridgeboost-run")
        try Self.renderLaunchScript(profile: profile, options: effectiveOptions).write(to: stagedLaunchScript, atomically: true, encoding: .utf8)

        let safeCommentTitle = profile.title
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let stagedRun = toolStageDir.appendingPathComponent("run")
        let runShim = """
        #!/bin/zsh
        # BridgeBoost compatibility entry point (\(safeCommentTitle))
        exec "${0:A:h}/bridgeboost-run" "$@"
        """
        try (runShim + "\n").write(to: stagedRun, atomically: true, encoding: .utf8)

        let escapedToolID = Self.vdfEscape(profile.toolID)
        let escapedDisplayName = Self.vdfEscape(profile.toolDisplayName)
        let compatVDF = """
        "compatibilitytools"
        {
          "compat_tools"
          {
            "\(escapedToolID)"
            {
              "install_path" "."
              "display_name" "\(escapedDisplayName)"
              "from_oslist" "windows"
              "to_oslist" "macos"
            }
          }
        }
        """
        try (compatVDF + "\n").write(to: toolStageDir.appendingPathComponent("compatibilitytool.vdf"), atomically: true, encoding: .utf8)

        let manifestVDF = """
        "manifest"
        {
          "version" "2"
          "commandline" "/run %verb%"
        }
        """
        try (manifestVDF + "\n").write(to: toolStageDir.appendingPathComponent("toolmanifest.vdf"), atomically: true, encoding: .utf8)
        try (profile.bridgeplayBuildID + "\n").write(to: toolStageDir.appendingPathComponent("build"), atomically: true, encoding: .utf8)
        try ("rosetta\n").write(to: toolStageDir.appendingPathComponent("bridgeboost-flavor"), atomically: true, encoding: .utf8)
        try (Self.patchRevision + "\n").write(to: toolStageDir.appendingPathComponent("bridgeboost-version"), atomically: true, encoding: .utf8)

        let stockAlerts = profile.stockBridgeplayToolURL.appendingPathComponent("bridgeplay-alerts.tsv")
        if fm.fileExists(atPath: stockAlerts.path) {
            try copyChecked(from: stockAlerts, to: toolStageDir.appendingPathComponent("bridgeplay-alerts.tsv"))
        }

        try await runProcess("/bin/chmod", ["755", stagedRun.path, stagedLaunchScript.path, stagedRunBase.path], log: log)
        try await runProcess("/bin/sh", ["-n", stagedRunBase.path], log: log)
        try await runProcess("/bin/zsh", ["-n", stagedRun.path], log: log)
        try await runProcess("/bin/zsh", ["-n", stagedLaunchScript.path], log: log)
        _ = await exitStatus("/usr/bin/xattr", ["-dr", "com.apple.quarantine", toolStageDir.path])

        log("Activating isolated runtime and Steam compatibility tool...")
        try Self.swapDirectory(staged: stageDir, destination: profile.isolatedRuntimeDirURL, backupParent: profile.compatRootURL)
        try Self.swapDirectory(staged: toolStageDir, destination: profile.installedToolDirURL, backupParent: profile.compatRootURL)
        _ = await exitStatus("/usr/bin/xattr", ["-dr", "com.apple.quarantine", profile.isolatedRuntimeDirURL.path])
        _ = await exitStatus("/usr/bin/xattr", ["-dr", "com.apple.quarantine", profile.installedToolDirURL.path])
        log("Cleared macOS quarantine flags on installed runtime and Steam tool.")
        let gstRegistry = profile.homeURL.appendingPathComponent(".cache/gstreamer-1.0/registry.x86_64.bin")
        try? fm.removeItem(at: gstRegistry)

        if autoApplySafeDefaults && profile.usesDiscoveryINI {
            if fm.fileExists(atPath: profile.gameUserSettingsURL.path) {
                try applySafeGameSettings(profile: profile, log: log)
            } else {
                log("GameUserSettings.ini not found yet — launch \(profile.title) once, then click Apply Safe Defaults in Configuration.")
            }
        }

        log("Install complete: \(profile.toolDisplayName) (opt-in exes: \(profile.optInExesEnvValue))")
    }

    func updateLaunchScriptOnly(profile: GameProfile, options: RuntimeOptions, log: @escaping Logger) async throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: profile.installedToolDirURL.path) else {
            throw PatchEngineError.prerequisiteMissing("Patched compatibility tool is not installed yet.")
        }
        let targetURL = fm.fileExists(atPath: profile.launchScriptURL.path) || !fm.fileExists(atPath: profile.legacyFinalsRunURL.path)
            ? profile.launchScriptURL
            : profile.legacyFinalsRunURL
        let tempFile = profile.installedToolDirURL.appendingPathComponent(".bridgeboost-run.tmp")
        defer { try? fm.removeItem(at: tempFile) }

        let content = Self.renderLaunchScript(profile: profile, options: options)
        try content.write(to: tempFile, atomically: true, encoding: .utf8)
        try await runProcess("/bin/chmod", ["755", tempFile.path], log: log)
        try await runProcess("/bin/zsh", ["-n", tempFile.path], log: log)

        if fm.fileExists(atPath: targetURL.path) {
            _ = try fm.replaceItemAt(targetURL, withItemAt: tempFile)
        } else {
            try fm.moveItem(at: tempFile, to: targetURL)
        }
        log("Updated launch configuration for \(profile.title).")
    }

    func runPreflight(profile: GameProfile, log: @escaping Logger) async throws {
        guard let payload = Self.resolvePayloadURL() else {
            throw PatchEngineError.payloadMissing("Bundle.main/Contents/Resources/Payload")
        }
        let preflight = payload.appendingPathComponent("preflight", isDirectory: true)
        let hostcheck = preflight.appendingPathComponent("hostcheck")
        let boundedRun = preflight.appendingPathComponent("bounded-run")
        let runtime = profile.isolatedCrossOverURL
        let fm = FileManager.default
        let majorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion

        guard fm.fileExists(atPath: runtime.path) else {
            throw PatchEngineError.prerequisiteMissing("Isolated patched runtime for \(profile.title) is not installed yet.")
        }

        log("Verifying code signatures...")
        let wineBin = runtime.appendingPathComponent("lib/wine/x86_64-unix/wine").path
        let wineOrig = runtime.appendingPathComponent("lib/wine/x86_64-unix/wine-nt-original").path
        let loader = runtime.appendingPathComponent("lib/arc-nt/runtime_loader").path
        let x87 = runtime.appendingPathComponent("lib/arc-nt/libRuntimeRosettax87").path
        let regions = runtime.appendingPathComponent("lib/arc-preview/bridgeboost-regions.dylib").path
        let skin = runtime.appendingPathComponent("lib/finals-skin-curve/finals-skin-curve.dylib").path
        for p in [wineBin, wineOrig, loader, regions, skin] {
            try await runProcess("/usr/bin/codesign", ["--verify", p], log: log)
        }
        if await exitStatus("/usr/bin/codesign", ["-dv", x87]) == 0 {
            throw PatchEngineError.prerequisiteMissing("libRuntimeRosettax87 must remain unsigned.")
        }
        log("Code signature checks passed (libRuntimeRosettax87 verified unsigned).")

        if majorVersion < 27 {
            log("macOS < 27 detected: skipping macOS 27.2 Rosetta ABI hostcheck/syscall probes (Wine-side patches verified).")
            return
        }

        log("Running hostcheck...")
        try await runProcess(hostcheck.path, [], log: log)

        let devStatus = try await captureProcess("/usr/sbin/DevToolsSecurity", ["-status"])
        guard devStatus.localizedCaseInsensitiveContains("enabled") else {
            throw PatchEngineError.prerequisiteMissing("Developer Tools mode is disabled. Click Enable next to Dev Mode first.")
        }

        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("bridgeboost-preflight.\(UUID().uuidString.prefix(8))", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }

        let baseEnv: [String: String] = [
            "HOME": profile.homeURL.path,
            "PATH": "\(runtime.appendingPathComponent("bin").path):/usr/bin:/bin:/usr/sbin:/sbin",
            "TMPDIR": scratch.path,
            "WINEPREFIX": scratch.appendingPathComponent("pfx").path,
            "CX_ROOT": runtime.path,
            "CX_HOME": profile.appSupportURL.appendingPathComponent("CrossOver").path,
            "WINEDLLPATH": "\(runtime.appendingPathComponent("lib/wine/x86_64-windows").path):\(runtime.appendingPathComponent("lib/wine/x86_64-unix").path)",
            "WINESERVER": runtime.appendingPathComponent("bin/wineserver").path,
            "WINEDEBUG": "-all",
            "WINEDLLOVERRIDES": "mscoree,mshtml=",
            "WINEMSYNC": "0",
            "DYLD_FALLBACK_LIBRARY_PATH": runtime.appendingPathComponent("lib").path,
            "CX_GRAPHICS_BACKEND": "d3dmetal",
            "BRIDGE_OPTIN_EXES": profile.optInExesEnvValue,
            "ARC_NT_USE_AOT": "1",
            "ARC_WINE_SYSCALL_DISPATCH": "1",
            "ARC_NT_WINE_DIR": runtime.appendingPathComponent("lib/wine/x86_64-unix").path,
            "ARC_PREVIEW_CODE_REGIONS": "1",
            "ARC_PREVIEW_NTDLL_PATH": runtime.appendingPathComponent("lib/wine/x86_64-windows/ntdll-arc.dll").path,
            "ARC_NT_LAB_TARGET_DYLD": regions,
            "ARC_VM_SELFTEST": "1",
            "CX_APPLEGPTK_LIBD3DSHARED_PATH": runtime.appendingPathComponent("lib/external/libd3dshared.dylib").path,
            "D3DMETAL_FRAMEWORK_PATH": runtime.appendingPathComponent("lib/external/D3DMetal.framework/D3DMetal").path
        ]

        let runtimeProbe = scratch.appendingPathComponent("runtime_probe.exe")
        for avx in ["0", "1"] {
            var env = baseEnv
            env["ROSETTA_ADVERTISE_AVX"] = avx
            log("Testing CPU / syscall / VM / code-region / TLS probes (ROSETTA_ADVERTISE_AVX=\(avx))...")
            _ = try? await runProcess(boundedRun.path, ["10", runtime.appendingPathComponent("bin/wineserver").path, "-k"], env: env, log: nil)
            for probe in ["ntflag", "ntwincontext", "ntchild"] {
                let exeSrc = preflight.appendingPathComponent("\(probe).exe")
                try? fm.removeItem(at: runtimeProbe)
                try fm.copyItem(at: exeSrc, to: runtimeProbe)
                try await runProcess(boundedRun.path, ["120", wineBin, runtimeProbe.path], env: env, log: log)
                log("PASS: \(probe) (AVX=\(avx))")
            }
            _ = try? await runProcess(boundedRun.path, ["10", runtime.appendingPathComponent("bin/wineserver").path, "-k"], env: env, log: nil)
        }
        log("All 6 CPU, syscall dispatch, VM search, code region, and TLS checks passed!")
    }

    func exportDiagnosticBundle(profile: GameProfile, snapshot: SystemSnapshot, options: RuntimeOptions, log: @escaping Logger) async throws -> URL {
        let fm = FileManager.default
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let folderName = "BridgeBoost-Diagnostics-\(profile.appID)-\(stamp)"
        let stageParent = FileManager.default.temporaryDirectory.appendingPathComponent("bb-diag-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let bundleRoot = stageParent.appendingPathComponent(folderName, isDirectory: true)
        try fm.createDirectory(at: bundleRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stageParent) }

        let summary = [
            "BridgeBoost Diagnostic Bundle",
            "Generated: \(ISO8601DateFormatter().string(from: Date()))",
            "Profile: \(profile.title) (AppID \(profile.appID), BuiltIn=\(profile.isBuiltIn))",
            "Tool ID: \(profile.toolID)",
            "Executables: \(profile.executableNames.joined(separator: ", "))",
            "OS: \(snapshot.macOSVersion)",
            "GPU: \(snapshot.gpuName) (HW RT: \(snapshot.supportsRaytracing))",
            "Rosetta 2: \(snapshot.rosettaInstalled)",
            "DevToolsSecurity: \(snapshot.devToolsEnabled)",
            "Bridgeplay WineCX 11.17: \(snapshot.stockBridgeplayInstalled)",
            "Game Installed: \(snapshot.gameInstalled) (\(snapshot.gameInstallPath ?? "not found"))",
            "Install State: \(snapshot.installState.badgeText)",
            "Shader Cache: \(snapshot.formattedShaderCacheSize)",
            "Diagnostic Capture Mode: \(options.diagnosticCaptureMode)",
            "Options: DXR=\(options.enableDXR) FullLaunch=\(options.forceFullLaunch) SkipOverlayShim=\(options.skipOverlayShim) Syscalls=\(options.enableSyscallDispatch) AVX=\(options.advertiseAVX) CodeRegions=\(options.enableCodeRegions) SkinCurve=\(options.enableSkinCurve)",
            "",
            "Findings:"
        ] + snapshot.findings.map { "- [\($0.severity.label)] \($0.title): \($0.detail)" }

        try summary.joined(separator: "\n").write(to: bundleRoot.appendingPathComponent("system-summary.txt"), atomically: true, encoding: .utf8)

        var filesToCollect: [(URL, String)] = [
            (profile.bridgeplayRunLogURL, "bridgeplay-run.log"),
            (profile.wineLogURL, "bridgeplay-wine.log"),
            (profile.skinCurveLogURL, "finals-skin-curve.log")
        ]
        if fm.fileExists(atPath: profile.launchScriptURL.path) {
            filesToCollect.append((profile.launchScriptURL, "bridgeboost-run.txt"))
        } else if fm.fileExists(atPath: profile.legacyFinalsRunURL.path) {
            filesToCollect.append((profile.legacyFinalsRunURL, "finals-run.txt"))
        }
        if profile.usesDiscoveryINI {
            filesToCollect.append((profile.gameUserSettingsURL, "GameUserSettings.ini"))
        }
        for (src, dstName) in filesToCollect where fm.fileExists(atPath: src.path) {
            try? fm.copyItem(at: src, to: bundleRoot.appendingPathComponent(dstName))
            log("Collected \(dstName)")
        }

        // Latest Unreal CrashContext.runtime-xml across any AppData/Local/<Game>/Saved/Crashes folder.
        if let xml = profile.findLatestUnrealCrashContextURL(), fm.fileExists(atPath: xml.path) {
            let crashFolder = xml.deletingLastPathComponent().lastPathComponent
            try? fm.copyItem(at: xml, to: bundleRoot.appendingPathComponent("latest-CrashContext.runtime-xml"))
            log("Collected latest Unreal crash context (\(crashFolder))")
        }

        // Recent macOS DiagnosticReports for wine, runtime_loader, or target game executables.
        let diagDirs = [
            profile.homeURL.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true),
            URL(fileURLWithPath: "/Library/Logs/DiagnosticReports", isDirectory: true)
        ]
        var diagMatchTokens = ["wine", "runtime_loader"]
        for exe in profile.executableNames {
            var base = exe.lowercased()
            if base.hasSuffix(".exe") {
                base.removeLast(4)
            }
            if base.count >= 3 && base != "game" && !diagMatchTokens.contains(base) {
                diagMatchTokens.append(base)
            }
        }
        let (diagUser, diagHosts) = Self.personalRedactionTargets()
        var copiedReports = 0
        for dir in diagDirs where fm.fileExists(atPath: dir.path) {
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
                let matching = items.filter { item in
                    let n = item.lastPathComponent.lowercased()
                    return diagMatchTokens.contains { n.contains($0) }
                }.sorted {
                    let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return d1 > d2
                }
                for item in matching.prefix(2) {
                    var safeName = item.lastPathComponent
                    for host in diagHosts {
                        safeName = safeName.replacingOccurrences(of: host, with: "host", options: [.caseInsensitive])
                    }
                    if diagUser.count >= 3 {
                        safeName = safeName.replacingOccurrences(of: diagUser, with: "user", options: [.caseInsensitive])
                    }
                    let dst = bundleRoot.appendingPathComponent("macOS-\(safeName)")
                    if (try? fm.copyItem(at: item, to: dst)) != nil {
                        copiedReports += 1
                    }
                }
            }
        }
        if copiedReports > 0 {
            log("Collected \(copiedReports) macOS DiagnosticReport(s)")
        }

        Self.redactPersonalInfo(in: bundleRoot, homeURL: profile.homeURL)
        log("Redacted local username and hostname from diagnostic files.")

        let desktopURL = profile.homeURL.appendingPathComponent("Desktop", isDirectory: true)
        try fm.createDirectory(at: desktopURL, withIntermediateDirectories: true)
        let zipURL = desktopURL.appendingPathComponent("\(folderName).zip")
        try? fm.removeItem(at: zipURL)

        log("Creating zip archive at \(zipURL.path)...")
        try await runProcess("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", bundleRoot.path, zipURL.path], log: log)
        return zipURL
    }

    func clearShaderCache(profile: GameProfile, log: @escaping Logger) throws {
        if SystemInspector.isProfileRunning(profile) {
            throw PatchEngineError.gameRunning(profile.title)
        }
        guard let cacheRoot = SystemInspector.d3dMetalCacheRootURL() else {
            log("Could not determine DARWIN_USER_CACHE_DIR.")
            return
        }
        let fm = FileManager.default
        var cleared = 0
        for exe in profile.d3dmCacheExeNames {
            let dir = cacheRoot.appendingPathComponent(exe, isDirectory: true)
            if fm.fileExists(atPath: dir.path) {
                try fm.removeItem(at: dir)
                log("Cleared D3DMetal shader cache: \(dir.path)")
                cleared += 1
            }
        }
        if cleared == 0 {
            log("No D3DMetal shader cache directories found to clear.")
        }
    }

    func applySafeGameSettings(profile: GameProfile, log: @escaping Logger) throws {
        if SystemInspector.isProfileRunning(profile) {
            throw PatchEngineError.gameRunning(profile.title)
        }
        let iniURL = profile.gameUserSettingsURL
        let fm = FileManager.default
        guard fm.fileExists(atPath: iniURL.path) else {
            throw PatchEngineError.prerequisiteMissing("GameUserSettings.ini has not been created yet. Launch \(profile.title) once first.")
        }

        let iniDir = iniURL.deletingLastPathComponent()
        let backupURL = iniDir.appendingPathComponent("GameUserSettings.ini.bak-\(Int(Date().timeIntervalSince1970))")
        try fm.copyItem(at: iniURL, to: backupURL)
        log("Backed up GameUserSettings.ini to \(backupURL.lastPathComponent)")
        if let items = try? fm.contentsOfDirectory(
            at: iniDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            let oldBackups = items
                .filter { $0.lastPathComponent.hasPrefix("GameUserSettings.ini.bak-") }
                .sorted {
                    let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return d1 > d2
                }
            for stale in oldBackups.dropFirst(3) {
                try? fm.removeItem(at: stale)
            }
        }

        let raw = try String(contentsOf: iniURL, encoding: .utf8)
        let lineEnding = raw.contains("\r\n") ? "\r\n" : "\n"
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        let replacements: [String: String] = [
            "NvReflexMode": "Off",
            "ReflexLatewarpMode": "Off",
            "bAntiLag2Enabled": "False",
            "DLSSFrameGenerationMode": "Off",
            "FSRFrameGenerationMode": "Off",
            "bInactiveWindowEnergySavingEnabled": "False",
            "RTXGIQuality": "Static",
            "ResolutionScalingMethod": "DLSS"
        ]

        var foundKeys: Set<String> = []
        for idx in lines.indices {
            let line = lines[idx]
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq])
            if let val = replacements[key] {
                lines[idx] = "\(key)=\(val)"
                foundKeys.insert(key)
            } else if key == "ResolutionSizeX" && line == "ResolutionSizeX=0" {
                lines[idx] = "ResolutionSizeX=1500"
            } else if key == "ResolutionSizeY" && line == "ResolutionSizeY=0" {
                lines[idx] = "ResolutionSizeY=974"
            } else if key == "LastUserConfirmedResolutionSizeX" && line == "LastUserConfirmedResolutionSizeX=0" {
                lines[idx] = "LastUserConfirmedResolutionSizeX=1500"
            } else if key == "LastUserConfirmedResolutionSizeY" && line == "LastUserConfirmedResolutionSizeY=0" {
                lines[idx] = "LastUserConfirmedResolutionSizeY=974"
            }
        }

        let missing = replacements.keys.filter { !foundKeys.contains($0) }.sorted()
        if !missing.isEmpty {
            let insertLines = missing.map { "\($0)=\(replacements[$0]!)" }
            if let secIdx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[/Script/EmbarkUserSettings.EmbarkGameUserSettings]" }) {
                lines.insert(contentsOf: insertLines, at: secIdx + 1)
            } else {
                if let last = lines.last, !last.isEmpty {
                    lines.append("")
                }
                lines.append("[/Script/EmbarkUserSettings.EmbarkGameUserSettings]")
                lines.append(contentsOf: insertLines)
            }
        }

        let updated = lines.joined(separator: lineEnding)
        try updated.write(to: iniURL, atomically: true, encoding: .utf8)
        log("Applied safe GameUserSettings.ini defaults (Reflex Off, AntiLag2 Off, Background Energy Saving Off, Static GI, DLSS / MetalFX).")
    }

    func applySF6BorderlessPreset(profile: GameProfile, log: @escaping Logger) throws {
        if SystemInspector.isProfileRunning(profile) {
            throw PatchEngineError.gameRunning(profile.title)
        }
        guard let installURL = profile.resolveSteamInstallURL() else {
            throw PatchEngineError.prerequisiteMissing("Could not locate Steam install folder for \(profile.title).")
        }
        let iniURL = installURL.appendingPathComponent("config.ini")
        let fm = FileManager.default
        guard fm.fileExists(atPath: iniURL.path) else {
            throw PatchEngineError.prerequisiteMissing("config.ini has not been created yet. Launch \(profile.title) once first, or press Option + Return in-game to toggle Borderless Window.")
        }

        let backupURL = installURL.appendingPathComponent("config.ini.bridgeboost-bak-\(Int(Date().timeIntervalSince1970))")
        try fm.copyItem(at: iniURL, to: backupURL)
        log("Backed up config.ini to \(backupURL.lastPathComponent)")
        if let items = try? fm.contentsOfDirectory(
            at: installURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            let oldBackups = items
                .filter { $0.lastPathComponent.hasPrefix("config.ini.bridgeboost-bak-") }
                .sorted {
                    let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return d1 > d2
                }
            for stale in oldBackups.dropFirst(3) {
                try? fm.removeItem(at: stale)
            }
        }

        let raw = try String(contentsOf: iniURL, encoding: .utf8)
        let lineEnding = raw.contains("\r\n") ? "\r\n" : "\n"
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        var inRenderConfig = false
        var updatedWindowMode = false
        var renderConfigIdx: Int?

        for idx in lines.indices {
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                let isRender = trimmed.caseInsensitiveCompare("[RenderConfig]") == .orderedSame
                inRenderConfig = isRender
                if isRender && renderConfigIdx == nil {
                    renderConfigIdx = idx
                }
                continue
            }
            if inRenderConfig, let eq = lines[idx].firstIndex(of: "=") {
                let key = lines[idx][..<eq].trimmingCharacters(in: .whitespaces)
                if key.caseInsensitiveCompare("WindowMode") == .orderedSame {
                    lines[idx] = "WindowMode=BorderlessWindow"
                    updatedWindowMode = true
                    break
                }
            }
        }

        if !updatedWindowMode {
            if let secIdx = renderConfigIdx {
                lines.insert("WindowMode=BorderlessWindow", at: secIdx + 1)
            } else {
                if let last = lines.last, !last.isEmpty {
                    lines.append("")
                }
                lines.append("[RenderConfig]")
                lines.append("WindowMode=BorderlessWindow")
            }
        }

        let updated = lines.joined(separator: lineEnding)
        try updated.write(to: iniURL, atomically: true, encoding: .utf8)
        log("Updated \(profile.title) config.ini: WindowMode=BorderlessWindow.")
    }

    func enableDevToolsSecurity(log: @escaping Logger) async throws {
        log("Requesting administrator permission to enable DevToolsSecurity...")
        try await runProcess("/usr/bin/osascript", [
            "-e",
            "do shell script \"/usr/sbin/DevToolsSecurity -enable\" with administrator privileges"
        ], log: log)
        log("Developer Tools mode enabled.")
    }

    func uninstallPatch(profile: GameProfile, log: @escaping Logger) throws {
        if SystemInspector.isProfileRunning(profile) {
            throw PatchEngineError.gameRunning(profile.title)
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: profile.installedToolDirURL.path) {
            try fm.removeItem(at: profile.installedToolDirURL)
            log("Removed Steam compatibility tool: \(profile.installedToolDirURL.path)")
        }
        if fm.fileExists(atPath: profile.isolatedRuntimeDirURL.path) {
            try fm.removeItem(at: profile.isolatedRuntimeDirURL)
            log("Removed isolated patched runtime: \(profile.isolatedRuntimeDirURL.path)")
        }
        log("Stock Bridgeplay, Steam game files, and your saved prefix remain untouched.")
    }

    // MARK: - Helpers

    private func copyChecked(from src: URL, to dst: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: src.path) else {
            throw PatchEngineError.prerequisiteMissing("Missing required file: \(src.path)")
        }
        do {
            try fm.copyItem(at: src, to: dst)
        } catch {
            throw PatchEngineError.prerequisiteMissing(
                "Failed to copy \(src.lastPathComponent) (\(src.path) -> \(dst.path)): \(error.localizedDescription)"
            )
        }
    }

    private static func personalRedactionTargets() -> (userName: String, hostCandidates: [String]) {
        let userName = NSUserName()
        var hostnameBuffer = [CChar](repeating: 0, count: Int(MAXHOSTNAMELEN) + 1)
        let fullHost: String
        if gethostname(&hostnameBuffer, hostnameBuffer.count) == 0 {
            hostnameBuffer[hostnameBuffer.count - 1] = 0
            fullHost = String(cString: hostnameBuffer)
        } else {
            fullHost = ""
        }
        let shortHost = fullHost.hasSuffix(".local") ? String(fullHost.dropLast(6)) : fullHost

        var hostCandidates: [String] = []
        for candidate in [fullHost, shortHost] {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count >= 4, !hostCandidates.contains(trimmed) {
                hostCandidates.append(trimmed)
            }
        }
        hostCandidates.sort { $0.count > $1.count }
        return (userName, hostCandidates)
    }

    private static func redactPersonalInfo(in directory: URL, homeURL: URL) {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let (userName, hostCandidates) = personalRedactionTargets()
        let steamIDRegex = try? NSRegularExpression(pattern: "\\b7656119\\d{10}\\b")

        for case let fileURL as URL in enumerator {
            guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey]),
                  vals.isRegularFile == true,
                  var text = try? String(contentsOf: fileURL, encoding: .utf8) else {
                continue
            }

            let original = text
            text = text.replacingOccurrences(of: homeURL.path, with: "/Users/<user>")
            if !userName.isEmpty {
                text = text.replacingOccurrences(
                    of: "/Users/\(userName)",
                    with: "/Users/<user>",
                    options: [.caseInsensitive]
                )
                text = text.replacingOccurrences(
                    of: "\\\\users\\\\\(userName)",
                    with: "\\\\users\\\\<user>",
                    options: [.caseInsensitive]
                )
                text = text.replacingOccurrences(
                    of: "\\users\\\(userName)",
                    with: "\\users\\<user>",
                    options: [.caseInsensitive]
                )
            }
            for host in hostCandidates {
                text = text.replacingOccurrences(of: host, with: "<host>", options: [.caseInsensitive])
            }
            if let steamIDRegex {
                let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
                text = steamIDRegex.stringByReplacingMatches(in: text, range: nsRange, withTemplate: "<steam-id>")
            }

            if text != original {
                try? text.write(to: fileURL, atomically: true, encoding: .utf8)
            }
        }
    }

    private static func renderLaunchScript(profile: GameProfile, options: RuntimeOptions) -> String {
        let dxrDefault = options.enableDXR ? "1" : "0"
        let fullLaunchDefault = options.forceFullLaunch ? "1" : "0"
        let wineDebugDefault = options.diagnosticCaptureMode ? "err+all,warn+seh,fixme-all" : "-all"
        let dyldDiagDefault = options.diagnosticCaptureMode ? "1" : "0"
        let overlayDefault = options.skipOverlayShim ? "1" : "0"
        let syscallsDefault = options.enableSyscallDispatch ? "1" : "0"
        let avxDefault = options.advertiseAVX ? "1" : "0"
        let regionsDefault = options.enableCodeRegions ? "1" : "0"

        let quotedAppID = shellSingleQuote(profile.appID)
        let mismatchMsg = shellSingleQuote("This compatibility tool is only for \(profile.title) (\(profile.appID)).")
        let hangMsg = shellSingleQuote("\(profile.title): the last session ended in a hang; the D3DMetal shader cache was cleared once.")
        let quotedOptIn = shellSingleQuote(profile.optInExesEnvValue)
        let cacheExeArgs = profile.d3dmCacheExeNames
            .map(shellSingleQuote)
            .joined(separator: " ")

        var script = """
        #!/bin/zsh
        emulate -LR zsh
        setopt ERR_EXIT NO_UNSET PIPE_FAIL

        arc_id=${STEAM_COMPAT_APP_ID:-${SteamAppId:-}}
        [[ $arc_id == \(quotedAppID) ]] || {
          print -u2 -- \(mismatchMsg)
          exit 1
        }
        for arc_other_id in "${SteamAppId:-}" "${SteamGameId:-}"; do
          [[ -z $arc_other_id || $arc_other_id == 0 || $arc_other_id == \(quotedAppID) ]] || {
            print -u2 -- "Conflicting Steam application ID; refusing this launch."
            exit 1
          }
        done

        export STEAM_COMPAT_DATA_PATH="\(profile.steamDataShellExpr)"
        case ${1:-} in
          getcompatpath)
            print -r -- "$STEAM_COMPAT_DATA_PATH"
            exit 0
            ;;
          shortcut-icons)
            exec "${0:A:h}/run-base" "$@"
            ;;
        esac

        [[ -n ${STEAM_COMPAT_INSTALL_PATH:-} && -d $STEAM_COMPAT_INSTALL_PATH ]] || {
          print -u2 -- "Steam did not provide an existing game installation path."
          exit 1
        }

        mkdir -p -- "$STEAM_COMPAT_DATA_PATH"

        """

        script += """
        case ${1:-} in
          run|waitforexitandrun)
            arc_prefix="$STEAM_COMPAT_DATA_PATH/pfx"
            arc_d3dm_root="$(/usr/bin/getconf DARWIN_USER_CACHE_DIR)d3dm"
            arc_stamp="$HOME/Library/Application Support/\(profile.isolatedRootRelPath)/shader-cache-checked"
            if [[ -f $arc_stamp ]]; then
              for arc_crash in "$arc_prefix"/drive_c/users/*/AppData/Local/*/Saved/Crashes/*/CrashContext.runtime-xml(N.); do
                [[ $arc_crash -nt $arc_stamp ]] || continue
                if /usr/bin/grep -q "Hang detected" "$arc_crash" 2>/dev/null; then
                  for arc_exe in \(cacheExeArgs); do
                    [[ ! -d "$arc_d3dm_root/$arc_exe" ]] || /bin/rm -rf -- "$arc_d3dm_root/$arc_exe"
                  done
                  print -u2 -- \(hangMsg)
                  break
                fi
              done
            fi
            /usr/bin/touch -- "$arc_stamp" 2>/dev/null || true
            ;;
        esac

        """

        script += """
        arc_runtime="\(profile.isolatedCrossOverShellExpr)"

        bb_default_optin=\(quotedOptIn)
        export BRIDGE_OPTIN_EXES="${BRIDGE_OPTIN_EXES:-$bb_default_optin}"
        unset bb_default_optin
        export ARC_PREVIEW_CODE_REGIONS="${ARC_PREVIEW_CODE_REGIONS:-\(regionsDefault)}"
        export ARC_NT_USE_AOT="${ARC_NT_USE_AOT:-\(syscallsDefault)}"
        export ARC_WINE_SYSCALL_DISPATCH="${ARC_WINE_SYSCALL_DISPATCH:-\(syscallsDefault)}"
        export WINEDEBUG="${WINEDEBUG:-\(wineDebugDefault)}"
        export BRIDGEBOOST_DYLD_DIAG="${BRIDGEBOOST_DYLD_DIAG:-${FINALS_DYLD_DIAG:-\(dyldDiagDefault)}}"
        export BRIDGEPLAY_FULL_LAUNCH="${BRIDGEPLAY_FULL_LAUNCH:-\(fullLaunchDefault)}"
        export CX_GRAPHICS_BACKEND="${CX_GRAPHICS_BACKEND:-d3dmetal}"
        export WINEMSYNC="${WINEMSYNC:-1}"
        export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-\(avxDefault)}"
        export D3DM_ENABLE_METALFX="${D3DM_ENABLE_METALFX:-1}"
        export D3DM_SUPPORT_DXR="${D3DM_SUPPORT_DXR:-\(dxrDefault)}"
        if [[ -z ${BRIDGEPLAY_NVAPI+x} && -z ${NOTPROTON_NVAPI+x} ]]; then
          export BRIDGEPLAY_NVAPI=1
        fi
        bb_pad_map='03000000c82d00001260000001000000,8BitDo Ultimate 2 Wireless,a:b0,b:b1,x:b3,y:b4,leftshoulder:b6,rightshoulder:b7,lefttrigger:a5,righttrigger:a4,back:b10,start:b11,guide:b12,leftstick:b13,rightstick:b14,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,leftx:a0,lefty:a1,rightx:a2,righty:a3,paddle1:b17,paddle2:b16,paddle3:b2,paddle4:b5,platform:Mac OS X,'
        if [[ -n ${SDL_GAMECONTROLLERCONFIG:-} ]]; then
          export SDL_GAMECONTROLLERCONFIG="${SDL_GAMECONTROLLERCONFIG}"$'\\n'"${bb_pad_map}"
        else
          export SDL_GAMECONTROLLERCONFIG="${bb_pad_map}"
        fi
        unset bb_pad_map
        export BRIDGEBOOST_AUTO_SKIP_OVERLAY_SHIM="${BRIDGEBOOST_AUTO_SKIP_OVERLAY_SHIM:-${FINALS_AUTO_SKIP_OVERLAY_SHIM:-\(overlayDefault)}}"

        if [[ ( ${SteamNoOverlayUI:-0} == 1 && ${BRIDGEBOOST_AUTO_SKIP_OVERLAY_SHIM:-1} == 1 ) || ${BRIDGEBOOST_NO_OVERLAY:-${FINALS_NO_OVERLAY:-0}} == 1 ]]; then
          typeset -a bb_dyld_kept=()
          typeset bb_dyld_entry
          for bb_dyld_entry in "${(@s/:/)${STEAM_DYLD_INSERT_LIBRARIES:-}}"; do
            [[ -n $bb_dyld_entry ]] || continue
            case ${bb_dyld_entry:t} in
              steamloader.dylib|gameoverlayrenderer.dylib) continue ;;
            esac
            bb_dyld_kept+=("$bb_dyld_entry")
          done
          if (( ${#bb_dyld_kept} )); then
            export STEAM_DYLD_INSERT_LIBRARIES="${(j/:/)bb_dyld_kept}"
          else
            unset STEAM_DYLD_INSERT_LIBRARIES
          fi
          unset bb_dyld_kept bb_dyld_entry
          export BRIDGEBOOST_SKIP_OVERLAY_SHIM=1
        else
          export BRIDGEBOOST_SKIP_OVERLAY_SHIM="${BRIDGEBOOST_SKIP_OVERLAY_SHIM:-${FINALS_SKIP_OVERLAY_SHIM:-0}}"
        fi

        """

        if options.enableSkinCurve {
            script += """
            export FINALS_SKIN_CURVE_LOG="${FINALS_SKIN_CURVE_LOG:-$STEAM_COMPAT_DATA_PATH/finals-skin-curve.log}"
            source "$arc_runtime/lib/finals-skin-curve/env.zsh" notproton || {
              print -u2 -- "BridgeBoost: skin-curve shader patch check failed. Reinstall the patch in BridgeBoost."
              exit 1
            }

            """
        }

        if !profile.defaultLaunchArgs.isEmpty {
            let quotedArgs = profile.defaultLaunchArgs.map(shellSingleQuote).joined(separator: " ")
            script += """
            case ${1:-} in
              run|waitforexitandrun)
                arc_has_language=0
                for arc_arg in "$@"; do
                  case ${arc_arg:l} in
                    -culture=*|-language=*) arc_has_language=1 ;;
                  esac
                done
                if (( ! arc_has_language )); then
                  set -- "$@" \(quotedArgs)
                fi
                ;;
            esac

            """
        }

        script += """
        exec "${0:A:h}/run-base" "$@"
        """
        return script
    }

    static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func vdfEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private static let supportedNtdllUUIDs: Set<String> = [
        "51a98c89-6a27-35fa-9209-dff6fbe14396",
        "adc45584-5ef7-3829-b5b9-76d2d9b8e0d4",
        "1ecf35e8-8e89-3769-a20e-5aead4c2cd0f",
        "464318a8-e76e-3d10-8d36-3a893dac6248",
        "9ea8faa8-d19d-3637-a70d-536e908779c7"
    ]

    static func readMachOUUID(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url), data.count >= 32 else { return nil }
        func u32(_ offset: Int) -> UInt32 {
            UInt32(data[offset])
                | (UInt32(data[offset + 1]) << 8)
                | (UInt32(data[offset + 2]) << 16)
                | (UInt32(data[offset + 3]) << 24)
        }
        let magic = u32(0)
        guard magic == 0xfeed_facf else { return nil }
        let ncmds = u32(16)
        var offset = 32
        for _ in 0..<ncmds {
            guard offset + 8 <= data.count else { break }
            let cmd = u32(offset)
            let cmdSize = Int(u32(offset + 4))
            guard cmdSize >= 8, offset + cmdSize <= data.count else { break }
            if cmd == 0x1b, cmdSize >= 24 { // LC_UUID
                let b = data[(offset + 8)..<(offset + 24)]
                let hex = b.map { String(format: "%02x", $0) }.joined()
                let idx0 = hex.startIndex
                let idx8 = hex.index(idx0, offsetBy: 8)
                let idx12 = hex.index(idx8, offsetBy: 4)
                let idx16 = hex.index(idx12, offsetBy: 4)
                let idx20 = hex.index(idx16, offsetBy: 4)
                return "\(hex[idx0..<idx8])-\(hex[idx8..<idx12])-\(hex[idx12..<idx16])-\(hex[idx16..<idx20])-\(hex[idx20...])"
            }
            offset += cmdSize
        }
        return nil
    }

    private static func createPatchedNtdllArc(crossOverRoot: URL) throws {
        let source = crossOverRoot.appendingPathComponent("lib/wine/x86_64-windows/ntdll.dll")
        let target = crossOverRoot.appendingPathComponent("lib/wine/x86_64-windows/ntdll-arc.dll")
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else {
            throw PatchEngineError.prerequisiteMissing("Missing ntdll.dll at \(source.path)")
        }
        let original = try Data(contentsOf: source)
        let digest = SHA256.hash(data: original).map { String(format: "%02x", $0) }.joined()
        let expectedSha = "4573d521671a48212670e7543aa9ebf0921e383dada69477f677f435df2bef5a"
        guard digest == expectedSha else {
            throw PatchEngineError.prerequisiteMissing("Unsupported ntdll.dll SHA-256: \(digest)")
        }

        let guardOffset = 0x637B6
        let patchOffset = 0x637B8
        let expectedGuard: [UInt8] = [0x85, 0xc0, 0x75, 0x76, 0x65, 0x48, 0x8b, 0x3c, 0x25, 0x30, 0x00, 0x00, 0x00]
        guard guardOffset + expectedGuard.count <= original.count,
              Array(original[guardOffset..<(guardOffset + expectedGuard.count)]) == expectedGuard,
              Array(original[patchOffset..<(patchOffset + 2)]) == [0x75, 0x76] else {
            throw PatchEngineError.prerequisiteMissing("CW HACK 18756 guard bytes do not match expected loader_init sequence.")
        }

        var patched = original
        patched[patchOffset] = 0xEB

        // Zero and recompute the PE optional header checksum field (optional + 64).
        guard 0x40 <= patched.count else {
            throw PatchEngineError.prerequisiteMissing("Invalid PE header in ntdll.dll")
        }
        let peOffset = Int(UInt32(patched[0x3C])
            | (UInt32(patched[0x3D]) << 8)
            | (UInt32(patched[0x3E]) << 16)
            | (UInt32(patched[0x3F]) << 24))
        let checksumOffset = peOffset + 24 + 64
        guard checksumOffset + 4 <= patched.count else {
            throw PatchEngineError.prerequisiteMissing("PE optional header checksum out of bounds in ntdll.dll")
        }
        for i in 0..<4 {
            patched[checksumOffset + i] = 0
        }
        var checksum: UInt32 = 0
        var idx = 0
        while idx < patched.count {
            let lo = UInt32(patched[idx])
            let hi = (idx + 1 < patched.count) ? UInt32(patched[idx + 1]) : 0
            checksum &+= (lo | (hi << 8))
            checksum = (checksum & 0xFFFF) &+ (checksum >> 16)
            idx += 2
        }
        checksum = (checksum & 0xFFFF) &+ (checksum >> 16)
        let finalChecksum = checksum &+ UInt32(patched.count)
        patched[checksumOffset] = UInt8(finalChecksum & 0xFF)
        patched[checksumOffset + 1] = UInt8((finalChecksum >> 8) & 0xFF)
        patched[checksumOffset + 2] = UInt8((finalChecksum >> 16) & 0xFF)
        patched[checksumOffset + 3] = UInt8((finalChecksum >> 24) & 0xFF)

        if fm.fileExists(atPath: target.path) {
            try fm.removeItem(at: target)
        }
        try patched.write(to: target, options: .atomic)
    }

    private static func deriveRunBase(
        stockRunURL: URL,
        destURL: URL,
        isolatedCrossOverShellExpr: String,
        launcherSuffix: String
    ) throws {
        func replaceOnce(_ text: String, _ old: String, _ new: String, label: String) throws -> String {
            let parts = text.components(separatedBy: old)
            let count = parts.count - 1
            guard count == 1 else {
                throw PatchEngineError.prerequisiteMissing(
                    "patch-run-base: anchor '\(label)' expected 1 match in Bridgeplay run script, found \(count)"
                )
            }
            return parts[0] + new + parts[1]
        }

        var text = try String(contentsOf: stockRunURL, encoding: .utf8)

        text = try replaceOnce(
            text,
            "if [ -n \"$np_tool_dir\" ] && [ -r \"$np_tool_dir/flavor\" ]; then\n  read -r np_flavor < \"$np_tool_dir/flavor\" || np_flavor=\"\"\nfi",
            "if [ -n \"$np_tool_dir\" ] && [ -r \"$np_tool_dir/flavor\" ]; then\n  read -r np_flavor < \"$np_tool_dir/flavor\" || np_flavor=\"\"\nelif [ -n \"$np_tool_dir\" ] && [ -r \"$np_tool_dir/bridgeboost-flavor\" ]; then\n  read -r np_flavor < \"$np_tool_dir/bridgeboost-flavor\" || np_flavor=\"\"\nelif [ -n \"$np_tool_dir\" ] && [ -r \"$np_tool_dir/finals-flavor\" ]; then\n  read -r np_flavor < \"$np_tool_dir/finals-flavor\" || np_flavor=\"\"\nfi",
            label: "flavor-fallback"
        )

        text = try replaceOnce(
            text,
            """
            CX_ROOT="$np_support/runners/crossover-$np_build/CrossOver"
            export CX_ROOT
            # CrossOver initializes Rosetta's Windows thread-state support even without D3DMetal.
            if [ -f "$CX_ROOT/lib64/apple_gptk/external/libd3dshared.dylib" ]; then
              export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib64/apple_gptk/external/libd3dshared.dylib"
            fi
            # WineCX with a Game Porting Toolkit linked in keeps libd3dshared in its own lib/external.
            if [ -z "${CX_APPLEGPTK_LIBD3DSHARED_PATH:-}" ] \\
              && [ -f "$CX_ROOT/lib/notproton-backends/d3dmetal.enabled" ] \\
              && [ -f "$CX_ROOT/lib/external/libd3dshared.dylib" ]; then
              export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib/external/libd3dshared.dylib"
            fi
            """,
            """
            CX_ROOT="\(isolatedCrossOverShellExpr)"
            export CX_ROOT
            export ARC_NT_WINE_DIR="$CX_ROOT/lib/wine/x86_64-unix"
            export ARC_PREVIEW_HELPER_PATH="$CX_ROOT/lib/arc-preview/bridgeboost-regions.dylib"
            export ARC_PREVIEW_NTDLL_PATH="$CX_ROOT/lib/wine/x86_64-windows/ntdll-arc.dll"
            export CX_APPLEGPTK_LIBD3DSHARED_PATH="$CX_ROOT/lib/external/libd3dshared.dylib"
            export D3DMETAL_FRAMEWORK_PATH="$CX_ROOT/lib/external/D3DMetal.framework/D3DMetal"
            """,
            label: "cx-root-and-arc-paths"
        )

        text = try replaceOnce(
            text,
            "  install_legacycompat\n  link_legacy_steam_dll",
            "  install_legacycompat\n  # Patched isolated launches do not need a Steam.dll link in the game directory.\n  # link_legacy_steam_dll",
            label: "skip-link-legacy-steam-dll"
        )

        text = try replaceOnce(
            text,
            "loader_root=\"$np_support/launchers/$app_id\"",
            "loader_root=\"$np_support/launchers/${app_id}-\(launcherSuffix)\"",
            label: "loader-root-isolation"
        )

        let launchProgressLog = "\"$np_support/launchers/$app_id/bridgeplay-wine.log\" \"$$\""
        if text.contains(launchProgressLog) {
            text = try replaceOnce(
                text,
                launchProgressLog,
                "\"$np_support/launchers/${app_id}-\(launcherSuffix)/bridgeplay-wine.log\" \"$$\"",
                label: "launch-progress-wine-log"
            )
        }

        text = try replaceOnce(
            text,
            "<key>CFBundleIdentifier</key><string>com.notproton.launcher.$app_id</string>",
            "<key>CFBundleIdentifier</key><string>com.notproton.launcher.$app_id.\(launcherSuffix)</string>",
            label: "bundle-id-isolation"
        )

        text = try replaceOnce(
            text,
            """
            [ "$bundle_fast" = 1 ] || stage_loader
            original_loader=$WINELOADER
            if [ -x "$loader_macos/wine" ]; then
              WINELOADER="$loader_app/Contents/MacOS/wine"
              # A loader with com.apple.developer.* entitlements (CrossOver 27's, backed by a
              # provisioning profile in its own wine.app) is killed when run from the game's bundle,
              # so it runs where it is.
              if /usr/bin/codesign -d --entitlements - "$loader_macos/wine" 2>/dev/null | grep -q 'com\\.apple\\.developer\\.'; then
                WINELOADER=$original_loader
                loader_hosts_ntdll=0
                echo "loader needs its own wine.app; running the engine's own loader" >> "$log" 2>&1 || true
              elif [ "$loader_hosts_ntdll" = 1 ]; then
                echo "loader and ntdll staged in bundle for game mode" >> "$log" 2>&1 || true
              else
                echo "loader staged in bundle for game mode" >> "$log" 2>&1 || true
              fi
            elif [ "$bundle_fast" = 1 ]; then
              WINELOADER=$bundle_loader
              loader_hosts_ntdll=$bundle_hosts
              echo "loader in the bundle unchanged since the last good launch" >> "$log" 2>&1 || true
            else
              echo "loader staging failed, game mode unavailable" >> "$log" 2>&1 || true
            fi
            """,
            """
            loader_hosts_ntdll=0
            original_loader=$WINELOADER
            echo "preserving private patched wine shim at $WINELOADER" >> "$log" 2>&1 || true
            """,
            label: "preserve-private-wine-shim"
        )

        text = try replaceOnce(
            text,
            "if [ -n \"\\$STEAM_DYLD_INSERT_LIBRARIES\" ]; then\n  if [ -f \"\\$shim\" ]; then",
            "if [ -n \"\\$STEAM_DYLD_INSERT_LIBRARIES\" ]; then\n  if [ -f \"\\$shim\" ] && [ \"\\${BRIDGEBOOST_SKIP_OVERLAY_SHIM:-\\${FINALS_SKIP_OVERLAY_SHIM:-0}}\" != 1 ]; then",
            label: "gate-overlay-shim"
        )

        text = try replaceOnce(
            text,
            "[ -n \"\\$NOTPROTON_GAME_CWD\" ] && cd \"\\$NOTPROTON_GAME_CWD\"",
            """
            if [ "\\${ARC_PREVIEW_CODE_REGIONS:-0}" = 1 ]; then
              if [ ! -f "\\$ARC_PREVIEW_HELPER_PATH" ]; then
                echo "BridgeBoost: required regions helper is missing (\\$ARC_PREVIEW_HELPER_PATH)" >&2
                exit 1
              fi
              export DYLD_INSERT_LIBRARIES="\\$ARC_PREVIEW_HELPER_PATH\\${DYLD_INSERT_LIBRARIES:+:\\$DYLD_INSERT_LIBRARIES}"
            fi
            if [ "\\${BRIDGEBOOST_DYLD_DIAG:-\\${FINALS_DYLD_DIAG:-0}}" = 1 ]; then
              export DYLD_PRINT_SEGMENTS=1
            fi
            [ -n "\\$NOTPROTON_GAME_CWD" ] && cd "\\$NOTPROTON_GAME_CWD"
            """,
            label: "inject-code-regions-and-diag"
        )

        text = try replaceOnce(
            text,
            "s/^(CX_APPLEGPTK_LIBD3DSHARED_PATH|",
            "s/^(BRIDGE_OPTIN_EXES|ARC_[A-Z0-9_]*|D3DMETAL_FRAMEWORK_PATH|CX_APPLEGPTK_LIBD3DSHARED_PATH|",
            label: "forward-env-regex"
        )

        text = try replaceOnce(
            text,
            "(DYLD_* | PATH | HOME | CX_ROOT | CX_HOME | STEAM_COMPAT_* | STEAM_DYLD_INSERT_LIBRARIES | \\",
            "(BRIDGE_OPTIN_EXES | ARC_* | DYLD_* | PATH | HOME | CX_ROOT | CX_HOME | D3DMETAL_FRAMEWORK_PATH | STEAM_COMPAT_* | STEAM_DYLD_INSERT_LIBRARIES | \\",
            label: "notproton-env-reserved"
        )

        text = try replaceOnce(
            text,
            "set -- \\\n  --env CX_ROOT=\"$CX_ROOT\" \\\n  --env CX_HOME=\"$CX_HOME\" \\\n",
            """
            set -- \\
              --env CX_ROOT="$CX_ROOT" \\
              --env CX_HOME="$CX_HOME" \\
              --env BRIDGE_OPTIN_EXES="${BRIDGE_OPTIN_EXES:-}" \\
              --env ARC_PREVIEW_CODE_REGIONS="${ARC_PREVIEW_CODE_REGIONS:-1}" \\
              --env ARC_NT_USE_AOT="${ARC_NT_USE_AOT:-1}" \\
              --env ARC_WINE_SYSCALL_DISPATCH="${ARC_WINE_SYSCALL_DISPATCH:-1}" \\
              --env ARC_NT_WINE_DIR="$ARC_NT_WINE_DIR" \\
              --env ARC_PREVIEW_HELPER_PATH="$ARC_PREVIEW_HELPER_PATH" \\
              --env ARC_PREVIEW_NTDLL_PATH="$ARC_PREVIEW_NTDLL_PATH" \\
              --env D3DMETAL_FRAMEWORK_PATH="$D3DMETAL_FRAMEWORK_PATH" \\
              --env BRIDGEBOOST_SKIP_OVERLAY_SHIM="${BRIDGEBOOST_SKIP_OVERLAY_SHIM:-${FINALS_SKIP_OVERLAY_SHIM:-0}}" \\
              --env BRIDGEBOOST_DYLD_DIAG="${BRIDGEBOOST_DYLD_DIAG:-${FINALS_DYLD_DIAG:-0}}" \\

            """,
            label: "explicit-env-flags"
        )

        let fm = FileManager.default
        try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: destURL, atomically: true, encoding: .utf8)
    }

    private static func cleanupStaleStageAndBackupDirs(in directory: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return
        }
        for item in items {
            let name = item.lastPathComponent
            if name.hasPrefix(".bridgeboost-runtime-stage.")
                || name.hasPrefix(".bridgeboost-tool-stage.")
                || (name.hasPrefix(".") && name.contains(".backup.")) {
                try? fm.removeItem(at: item)
            }
        }
    }

    private static func swapDirectory(staged: URL, destination: URL, backupParent: URL) throws {
        let fm = FileManager.default
        let backup = backupParent.appendingPathComponent(".\(destination.lastPathComponent).backup.\(UUID().uuidString.prefix(6))")
        var movedOld = false
        if fm.fileExists(atPath: destination.path) {
            try fm.moveItem(at: destination, to: backup)
            movedOld = true
        }
        do {
            try fm.moveItem(at: staged, to: destination)
            if movedOld {
                try? fm.removeItem(at: backup)
            }
        } catch {
            if movedOld && !fm.fileExists(atPath: destination.path) {
                try? fm.moveItem(at: backup, to: destination)
            }
            throw error
        }
    }

    private final class LockedLineBuffer: @unchecked Sendable {
        private let lock = NSLock()
        private let eofGroup = DispatchGroup()
        private var pending = Data()
        private var eofLeft = false
        private var finished = false

        init() {
            eofGroup.enter()
        }

        func signalEOF() {
            lock.lock()
            let shouldLeave = !eofLeft
            if shouldLeave {
                eofLeft = true
            }
            lock.unlock()
            if shouldLeave {
                eofGroup.leave()
            }
        }

        func waitForEOF(timeout: DispatchTime) {
            _ = eofGroup.wait(timeout: timeout)
        }

        func appendAndDrainLines(_ chunk: Data) -> [String] {
            lock.lock()
            defer { lock.unlock() }
            guard !finished else { return [] }
            pending.append(chunk)
            return drainCompleteLinesLocked()
        }

        func finishAndDrainRemaining() -> [String] {
            lock.lock()
            defer { lock.unlock() }
            finished = true
            var out = drainCompleteLinesLocked()
            if !pending.isEmpty {
                let tail = String(decoding: pending, as: UTF8.self)
                pending.removeAll()
                let extra = tail.components(separatedBy: .newlines).filter { !$0.isEmpty }
                out.append(contentsOf: extra)
            }
            return out
        }

        private func drainCompleteLinesLocked() -> [String] {
            var out: [String] = []
            while let nl = pending.firstIndex(of: 0x0A) {
                var lineBytes = pending[pending.startIndex..<nl]
                if lineBytes.last == 0x0D {
                    lineBytes = lineBytes.dropLast()
                }
                pending.removeSubrange(pending.startIndex...nl)
                let line = String(decoding: lineBytes, as: UTF8.self).trimmingCharacters(in: .newlines)
                if !line.isEmpty {
                    out.append(line)
                }
            }
            return out
        }
    }

    private func runProcess(_ executable: String, _ args: [String], env: [String: String]? = nil, log: Logger?) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = args
                if let env {
                    process.environment = env
                }

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe

                let ioQueue = DispatchQueue(label: "com.bridgeboost.process.io")
                let lineBuffer = LockedLineBuffer()
                pipe.fileHandleForReading.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        handle.readabilityHandler = nil
                        lineBuffer.signalEOF()
                        return
                    }
                    ioQueue.async {
                        for line in lineBuffer.appendAndDrainLines(data) {
                            log?(line)
                        }
                    }
                }

                process.terminationHandler = { proc in
                    let status = proc.terminationStatus
                    DispatchQueue.global(qos: .userInitiated).async {
                        lineBuffer.waitForEOF(timeout: .now() + .milliseconds(250))
                        pipe.fileHandleForReading.readabilityHandler = nil
                        lineBuffer.signalEOF()

                        let remaining = ioQueue.sync {
                            lineBuffer.finishAndDrainRemaining()
                        }
                        for line in remaining {
                            log?(line)
                        }

                        if status == 0 {
                            continuation.resume()
                        } else {
                            continuation.resume(throwing: PatchEngineError.commandFailed((executable as NSString).lastPathComponent, status))
                        }
                    }
                }

                do {
                    try process.run()
                    try? pipe.fileHandleForWriting.close()
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    try? pipe.fileHandleForWriting.close()
                    lineBuffer.signalEOF()
                    _ = ioQueue.sync {
                        lineBuffer.finishAndDrainRemaining()
                    }
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func captureProcess(_ executable: String, _ args: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = args
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe
                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(returning: String(data: data, encoding: .utf8) ?? "")
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func exitStatus(_ executable: String, _ args: [String]) async -> Int32 {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = args
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                do {
                    try process.run()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus)
                } catch {
                    continuation.resume(returning: -1)
                }
            }
        }
    }
}
