import CryptoKit
import Foundation
import Metal

enum InstallState: Equatable, Sendable {
    case notInstalled
    case upToDate
    case updateAvailable
    case incomplete(String)

    var badgeText: String {
        switch self {
        case .notInstalled: return "Not Installed"
        case .upToDate: return "Installed • Ready"
        case .updateAvailable: return "Update Available"
        case .incomplete: return "Repair Needed"
        }
    }
}

struct DiagnosticFinding: Identifiable, Equatable, Sendable {
    enum Severity: Sendable {
        case ok, info, warning, issue

        var label: String {
            switch self {
            case .ok: return "OK"
            case .info: return "INFO"
            case .warning: return "WARN"
            case .issue: return "ISSUE"
            }
        }
    }

    var id: String { "\(severity.label)|\(title)|\(detail)" }
    let severity: Severity
    let title: String
    let detail: String
}

struct SystemSnapshot: Equatable, Sendable {
    let gpuName: String
    let supportsRaytracing: Bool
    let macOSVersion: String
    let macOSMajorVersion: Int
    let rosettaInstalled: Bool
    let devToolsEnabled: Bool
    let stockBridgeplayInstalled: Bool
    let stockBridgeplayRunFound: Bool
    let steamInstalled: Bool
    let steamToolSelected: Bool
    let gameInstalled: Bool
    let gameInstallPath: String?
    let gameRunning: Bool
    let installState: InstallState
    let shaderCacheBytes: UInt64
    let shaderCacheDirPaths: [String]
    let lastCrashSummary: String?
    let hasUnsafeGameSettings: Bool
    let findings: [DiagnosticFinding]

    var formattedShaderCacheSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useKB]
        formatter.countStyle = .file
        return shaderCacheBytes == 0 ? "Empty" : formatter.string(fromByteCount: Int64(shaderCacheBytes))
    }

    var canInstall: Bool {
        rosettaInstalled && stockBridgeplayInstalled && stockBridgeplayRunFound && !gameRunning
    }

    static func placeholder(profile: GameProfile) -> SystemSnapshot {
        let device = MTLCreateSystemDefaultDevice()
        let gpuName = device?.name ?? "Apple Silicon GPU"
        let supportsRT = SystemInspector.supportsHardwareRaytracing(device: device)
        let osVer = ProcessInfo.processInfo.operatingSystemVersion
        let macOSVersion = "macOS \(osVer.majorVersion).\(osVer.minorVersion).\(osVer.patchVersion)"
        return SystemSnapshot(
            gpuName: gpuName,
            supportsRaytracing: supportsRT,
            macOSVersion: macOSVersion,
            macOSMajorVersion: osVer.majorVersion,
            rosettaInstalled: false,
            devToolsEnabled: false,
            stockBridgeplayInstalled: false,
            stockBridgeplayRunFound: false,
            steamInstalled: false,
            steamToolSelected: false,
            gameInstalled: false,
            gameInstallPath: nil,
            gameRunning: false,
            installState: .notInstalled,
            shaderCacheBytes: 0,
            shaderCacheDirPaths: [],
            lastCrashSummary: nil,
            hasUnsafeGameSettings: false,
            findings: [
                DiagnosticFinding(
                    severity: .info,
                    title: "Checking environment for \(profile.title)...",
                    detail: "Inspecting Bridgeplay, Rosetta 2, Steam library, and shader cache."
                )
            ]
        )
    }
}

enum SystemInspector {
    static func supportsHardwareRaytracing(device: MTLDevice?) -> Bool {
        guard let device else { return false }
        // On macOS 27 Metal 4, MTLDevice.supportsRaytracing returns true on M1/M2 (Apple7/Apple8)
        // via software RT fallback. Hardware ray-tracing cores exist on Apple9+ (M3 and newer).
        if device.supportsFamily(.apple7) {
            return device.supportsRaytracing && device.supportsFamily(.apple9)
        }
        return device.supportsRaytracing
    }

    static func collect(profile: GameProfile, payloadURL: URL?) -> SystemSnapshot {
        let fm = FileManager.default
        let device = MTLCreateSystemDefaultDevice()
        let gpuName = device?.name ?? "Apple Silicon GPU"
        let supportsRT = supportsHardwareRaytracing(device: device)
        let osVer = ProcessInfo.processInfo.operatingSystemVersion
        let macOSVersion = "macOS \(osVer.majorVersion).\(osVer.minorVersion).\(osVer.patchVersion)"

        let rosettaInstalled = fm.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime")
            || fm.fileExists(atPath: "/usr/libexec/rosetta/runtime")

        let devToolsOut = runQuickCommand("/usr/sbin/DevToolsSecurity", args: ["-status"]) ?? ""
        let devToolsEnabled = devToolsOut.localizedCaseInsensitiveContains("enabled")

        let stockBridgeplayInstalled = fm.fileExists(
            atPath: profile.stockBridgeplayRunnerURL.appendingPathComponent("lib/wine/x86_64-unix/ntdll.so").path
        )
        let stockBridgeplayRunFound = fm.fileExists(atPath: profile.stockBridgeplayRunURL.path)
        let steamInstalled = fm.fileExists(
            atPath: profile.appSupportURL.appendingPathComponent("Steam/Steam.AppBundle").path
        )

        let resolvedInstallURL = profile.resolveSteamInstallURL()
        let gameInstalled = resolvedInstallURL != nil
        let gameRunning = isProfileRunning(profile)

        let installState = inspectInstallState(profile: profile, payloadURL: payloadURL)
        let selectedSteamTool = readSelectedSteamCompatTool(steamRootURL: profile.steamRootURL, appID: profile.appID)
        let steamToolSelected = (selectedSteamTool == profile.toolID)

        let cacheRoot = d3dMetalCacheRootURL()
        var cacheBytes: UInt64 = 0
        var cacheDirs: [String] = []
        if let cacheRoot {
            for exe in profile.d3dmCacheExeNames {
                let dir = cacheRoot.appendingPathComponent(exe, isDirectory: true)
                if fm.fileExists(atPath: dir.path) {
                    cacheDirs.append(dir.path)
                    cacheBytes += directorySize(url: dir)
                }
            }
        }

        let dxrEnabled = RuntimeOptions.load(from: profile.launchScriptURL, profile: profile, supportsRaytracing: supportsRT).enableDXR
        let iniCheck = profile.usesDiscoveryINI
            ? inspectGameUserSettings(url: profile.gameUserSettingsURL, dxrEnabled: dxrEnabled)
            : []
        let wineLogTail = readTailUTF8(url: profile.wineLogURL)
        let crashSummary = inspectLatestCrash(profile: profile, wineLogTail: wineLogTail)
        let findings = buildFindings(
            profile: profile,
            macOSMajorVersion: osVer.majorVersion,
            rosettaInstalled: rosettaInstalled,
            devToolsEnabled: devToolsEnabled,
            stockBridgeplayInstalled: stockBridgeplayInstalled,
            stockBridgeplayRunFound: stockBridgeplayRunFound,
            gameInstalled: gameInstalled,
            supportsRT: supportsRT,
            installState: installState,
            cacheBytes: cacheBytes,
            iniIssues: iniCheck,
            crashSummary: crashSummary,
            wineLogTail: wineLogTail
        )

        return SystemSnapshot(
            gpuName: gpuName,
            supportsRaytracing: supportsRT,
            macOSVersion: macOSVersion,
            macOSMajorVersion: osVer.majorVersion,
            rosettaInstalled: rosettaInstalled,
            devToolsEnabled: devToolsEnabled,
            stockBridgeplayInstalled: stockBridgeplayInstalled,
            stockBridgeplayRunFound: stockBridgeplayRunFound,
            steamInstalled: steamInstalled,
            steamToolSelected: steamToolSelected,
            gameInstalled: gameInstalled,
            gameInstallPath: resolvedInstallURL?.path,
            gameRunning: gameRunning,
            installState: installState,
            shaderCacheBytes: cacheBytes,
            shaderCacheDirPaths: cacheDirs,
            lastCrashSummary: crashSummary,
            hasUnsafeGameSettings: !iniCheck.isEmpty,
            findings: findings
        )
    }

    static func readSelectedSteamCompatTool(steamRootURL: URL, appID: String) -> String? {
        let configURL = steamRootURL.appendingPathComponent("config/config.vdf")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            return nil
        }

        var awaitingMappingOpen = false
        var mappingDepth = 0
        var awaitingAppOpen = false
        var appDepth: Int?

        for rawLine in text.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if mappingDepth == 0 {
                if awaitingMappingOpen {
                    if trimmed == "{" {
                        mappingDepth = 1
                    }
                    awaitingMappingOpen = false
                } else if trimmed.caseInsensitiveCompare("\"CompatToolMapping\"") == .orderedSame {
                    awaitingMappingOpen = true
                }
                continue
            }

            if trimmed == "{" {
                mappingDepth += 1
                if awaitingAppOpen {
                    appDepth = mappingDepth
                    awaitingAppOpen = false
                }
                continue
            }

            if trimmed == "}" {
                if appDepth == mappingDepth {
                    return nil
                }
                mappingDepth -= 1
                if mappingDepth == 0 {
                    return nil
                }
                continue
            }

            if mappingDepth == 1 {
                if trimmed == "\"\(appID)\"" {
                    awaitingAppOpen = true
                } else {
                    awaitingAppOpen = false
                }
            } else if let targetDepth = appDepth, mappingDepth == targetDepth {
                if trimmed.hasPrefix("\"name\"") {
                    let tail = String(trimmed.dropFirst("\"name\"".count))
                    let parts = tail.split(separator: "\"", omittingEmptySubsequences: false)
                    if parts.count >= 2 {
                        let value = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                        return value.isEmpty ? nil : value
                    }
                }
            }
        }
        return nil
    }

    static func d3dMetalCacheRootURL() -> URL? {
        guard let darwinCache = runQuickCommand("/usr/bin/getconf", args: ["DARWIN_USER_CACHE_DIR"])?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !darwinCache.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: darwinCache, isDirectory: true).appendingPathComponent("d3dm", isDirectory: true)
    }

    static func isProfileRunning(_ profile: GameProfile) -> Bool {
        let exeNames = profile.executableNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard !exeNames.isEmpty,
              let psOutput = runQuickCommand("/bin/ps", args: ["-axo", "pid=,args="]) else {
            return false
        }

        let selfPID = Int32(ProcessInfo.processInfo.processIdentifier)
        let runtimeMarkers = ["wine", "crossover", "bridgeplay", "steamapps", "drive_c", "z:\\", "c:\\"]

        for rawLine in psOutput.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard parts.count == 2,
                  let pid = Int32(parts[0]),
                  pid != selfPID else {
                continue
            }
            let cmd = String(parts[1]).lowercased()
            if cmd.hasPrefix("/bin/ps ") || cmd == "/bin/ps" { continue }
            guard runtimeMarkers.contains(where: { cmd.contains($0) }) else { continue }

            for exe in exeNames {
                if containsToken(cmd, token: exe) {
                    return true
                }
            }
        }
        return false
    }

    private static func containsToken(_ haystack: String, token: String) -> Bool {
        var searchStart = haystack.startIndex
        while let range = haystack.range(of: token, range: searchStart..<haystack.endIndex) {
            let validLeading: Bool
            if range.lowerBound == haystack.startIndex {
                validLeading = true
            } else {
                let prev = haystack[haystack.index(before: range.lowerBound)]
                validLeading = prev.isWhitespace || prev == "/" || prev == "\\" || prev == "\"" || prev == "'"
            }

            let validTrailing: Bool
            if range.upperBound == haystack.endIndex {
                validTrailing = true
            } else {
                let next = haystack[range.upperBound]
                validTrailing = next.isWhitespace || next == "\"" || next == "'" || next == "\0"
            }

            if validLeading && validTrailing {
                return true
            }
            searchStart = range.upperBound
        }
        return false
    }

    private static func inspectInstallState(profile: GameProfile, payloadURL: URL?) -> InstallState {
        let fm = FileManager.default
        let runtimeExists = fm.fileExists(atPath: profile.isolatedCrossOverURL.path)
        let toolExists = fm.fileExists(atPath: profile.installedToolDirURL.path)
        if !runtimeExists && !toolExists {
            return .notInstalled
        }

        let hasLegacyLayout = fm.fileExists(atPath: profile.legacyFinalsRunURL.path)
            || fm.fileExists(atPath: profile.legacyRegionsDylibURL.path)

        let baseRequired = [
            profile.installedToolDirURL.appendingPathComponent("run"),
            profile.installedToolDirURL.appendingPathComponent("run-base"),
            profile.installedToolDirURL.appendingPathComponent("compatibilitytool.vdf"),
            profile.isolatedCrossOverURL.appendingPathComponent("lib/arc-nt/runtime_loader"),
            profile.isolatedCrossOverURL.appendingPathComponent("lib/arc-nt/libRuntimeRosettax87"),
            profile.isolatedCrossOverURL.appendingPathComponent("lib/wine/x86_64-unix/wine"),
            profile.isolatedCrossOverURL.appendingPathComponent("lib/wine/x86_64-unix/wine-nt-original"),
            profile.isolatedCrossOverURL.appendingPathComponent("lib/wine/x86_64-windows/ntdll-arc.dll")
        ]
        for file in baseRequired where !fm.fileExists(atPath: file.path) {
            return .incomplete("Missing \(file.lastPathComponent)")
        }

        if !fm.fileExists(atPath: profile.launchScriptURL.path) || !fm.fileExists(atPath: profile.installedRegionsDylibURL.path) {
            return hasLegacyLayout ? .updateAvailable : .incomplete("Missing bridgeboost-run or bridgeboost-regions.dylib")
        }

        let vdfURL = profile.installedToolDirURL.appendingPathComponent("compatibilitytool.vdf")
        let escapedDisplayName = PatchEngine.vdfEscape(profile.toolDisplayName)
        if let vdfText = try? String(contentsOf: vdfURL, encoding: .utf8),
           !vdfText.contains("\"display_name\" \"\(escapedDisplayName)\"") {
            return .updateAvailable
        }

        let versionURL = profile.installedToolDirURL.appendingPathComponent("bridgeboost-version")
        guard let stampedVersion = try? String(contentsOf: versionURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              PatchEngine.compatiblePatchRevisions.contains(stampedVersion) else {
            return .updateAvailable
        }

        if let payloadURL {
            let pairedFiles: [(URL, URL)] = [
                (payloadURL.appendingPathComponent("bridgeboost-regions.dylib"), profile.installedRegionsDylibURL),
                (payloadURL.appendingPathComponent("wine"), profile.installedWineShimURL),
                (payloadURL.appendingPathComponent("runtime_loader"), profile.isolatedCrossOverURL.appendingPathComponent("lib/arc-nt/runtime_loader")),
                (payloadURL.appendingPathComponent("libRuntimeRosettax87"), profile.isolatedCrossOverURL.appendingPathComponent("lib/arc-nt/libRuntimeRosettax87")),
                (payloadURL.appendingPathComponent("finals-skin-curve/finals-skin-curve.dylib"), profile.isolatedCrossOverURL.appendingPathComponent("lib/finals-skin-curve/finals-skin-curve.dylib"))
            ]
            for (src, dst) in pairedFiles {
                if let a = sha256Hex(url: src),
                   let b = sha256Hex(url: dst),
                   a != b {
                    return .updateAvailable
                }
            }
            let gstasfSrc = payloadURL.appendingPathComponent("libgstasf.dylib")
            if let expected = sha256Hex(url: gstasfSrc) {
                let gstasfDst = profile.isolatedCrossOverURL.appendingPathComponent("lib/gstreamer-1.0/libgstasf.dylib")
                if sha256Hex(url: gstasfDst) != expected {
                    return .updateAvailable
                }
            }
        }
        return .upToDate
    }

    private static func inspectGameUserSettings(url: URL, dxrEnabled: Bool) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var issues: [String] = []
        if text.contains("NvReflexMode=Enabled") {
            issues.append("NvReflexMode=Enabled (can hang D3DMetal swapchain)")
        }
        if text.contains("bAntiLag2Enabled=True") {
            issues.append("bAntiLag2Enabled=True")
        }
        if !dxrEnabled && (text.contains("RTXGIQuality=Dynamic") || text.contains("RTXGIQuality=High")) {
            issues.append("Dynamic RTXGI enabled while DXR is Off (set GI to Static)")
        }
        if text.contains("ResolutionScalingMethod=FSR") {
            issues.append("ResolutionScalingMethod=FSR (switch to DLSS / MetalFX)")
        }
        if text.contains("ResolutionSizeX=0\r") || text.contains("ResolutionSizeX=0\n") {
            issues.append("ResolutionSizeX=0 (splash exit risk)")
        }
        return issues
    }

    private static func inspectLatestCrash(profile: GameProfile, wineLogTail: String?) -> String? {
        if let wineLogTail, wineLogTail.contains("Exception c0000005 in system thread") {
            return "Native Unix-thread access violation seen in wine log — enable Capture Mode or Update Patch"
        }
        guard let xmlURL = profile.findLatestUnrealCrashContextURL(),
              let xml = try? String(contentsOf: xmlURL, encoding: .utf8) else {
            return nil
        }
        if xml.contains("Hang detected") {
            let folderName = xmlURL.deletingLastPathComponent().lastPathComponent
            return "Previous Unreal crash was a hang (\(folderName))"
        }
        return nil
    }

    private static func buildFindings(
        profile: GameProfile,
        macOSMajorVersion: Int,
        rosettaInstalled: Bool,
        devToolsEnabled: Bool,
        stockBridgeplayInstalled: Bool,
        stockBridgeplayRunFound: Bool,
        gameInstalled: Bool,
        supportsRT: Bool,
        installState: InstallState,
        cacheBytes: UInt64,
        iniIssues: [String],
        crashSummary: String?,
        wineLogTail: String?
    ) -> [DiagnosticFinding] {
        var list: [DiagnosticFinding] = []
        if !rosettaInstalled {
            list.append(DiagnosticFinding(
                severity: .issue,
                title: "Rosetta 2 not detected",
                detail: "Install Rosetta 2 (softwareupdate --install-rosetta) before patching."
            ))
        }
        if macOSMajorVersion < 27 {
            list.append(DiagnosticFinding(
                severity: .info,
                title: "macOS \(macOSMajorVersion) detected — Wine-side fixes mode",
                detail: "The Rosetta 27.2 syscall patch defaults to Off on macOS \(macOSMajorVersion). Wine still runs on normal Rosetta 2 with memory, TLS, and DXR fixes active."
            ))
        }
        if !stockBridgeplayInstalled || !stockBridgeplayRunFound {
            list.append(DiagnosticFinding(
                severity: .issue,
                title: "Bridgeplay WineCX 11.17 runtime missing",
                detail: "Open Bridgeplay and ensure the WineCX 11.17 runner and Steam compatibility tool are installed."
            ))
        }
        if !devToolsEnabled {
            list.append(DiagnosticFinding(
                severity: macOSMajorVersion >= 27 ? .warning : .info,
                title: "Developer Tools mode is disabled",
                detail: macOSMajorVersion >= 27
                    ? "Required by runtime_loader for fast syscall dispatch. Click Enable next to Dev Mode."
                    : "Only needed for the optional macOS 27.2+ Rosetta syscall patch (not required on macOS \(macOSMajorVersion))."
            ))
        }
        if !gameInstalled {
            list.append(DiagnosticFinding(
                severity: .info,
                title: "\(profile.title) not found in Steam library yet",
                detail: "You can install the compatibility tool now and launch once Steam finishes downloading AppID \(profile.appID)."
            ))
        }
        if !supportsRT {
            list.append(DiagnosticFinding(
                severity: .info,
                title: "Non-RT Apple Silicon GPU detected",
                detail: "DXR ray tracing is locked Off (D3DM_SUPPORT_DXR=0) on M1/M2 GPUs to avoid PSO compile crashes."
            ))
        }
        if !iniIssues.isEmpty {
            list.append(DiagnosticFinding(
                severity: .warning,
                title: "Unsafe options in GameUserSettings.ini",
                detail: iniIssues.joined(separator: " • ") + ". Use Apply Safe Defaults in Configuration."
            ))
        }
        if let wineLogTail,
           wineLogTail.contains("NtProtectVirtualMemory bad pointer guarded") {
            list.append(DiagnosticFinding(
                severity: .ok,
                title: "NtProtectVirtualMemory pointer guard active",
                detail: "Intercepted invalid Wine memory-protect probe safely so startup stays stable."
            ))
        }
        if profile.enableSkinCurveByDefault,
           let skinText = readTailUTF8(url: profile.skinCurveLogURL) {
            let replacedCount = skinText.components(separatedBy: "REPLACE original=").count - 1
            if replacedCount > 0 {
                list.append(DiagnosticFinding(
                    severity: .ok,
                    title: "S12 skin-curve structural shader patch active",
                    detail: "Patched \(replacedCount) shader replacement event(s) in recorded logs."
                ))
            }
        }
        if cacheBytes > 900 * 1024 * 1024 {
            list.append(DiagnosticFinding(
                severity: .warning,
                title: "D3DMetal shader cache is large",
                detail: "If you hit a freeze or long hang, clear the D3DMetal shader cache while the game is closed."
            ))
        } else if let crashSummary {
            list.append(DiagnosticFinding(
                severity: .info,
                title: crashSummary,
                detail: "If crashes persist, turn on Diagnostic Capture Mode, reproduce once, and click Export Debug Bundle."
            ))
        }
        if installState == .upToDate && list.allSatisfy({ $0.severity == .ok || $0.severity == .info }) {
            list.append(DiagnosticFinding(
                severity: .ok,
                title: "Ready to play via Steam",
                detail: "Select \"\(profile.toolDisplayName)\" in Steam → Properties → Compatibility for \(profile.title)."
            ))
        }
        return list
    }

    static func sha256Hex(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func readTailUTF8(url: URL, maxBytes: UInt64 = 1_048_576) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        let start = size > maxBytes ? size - maxBytes : 0
        try? handle.seek(toOffset: start)
        let data = (try? handle.readToEnd()) ?? Data()
        guard !data.isEmpty else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private static func directorySize(url: URL) -> UInt64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  vals.isRegularFile == true,
                  let sz = vals.fileSize else {
                continue
            }
            total += UInt64(sz)
        }
        return total
    }

    private static func runQuickCommand(_ path: String, args: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
