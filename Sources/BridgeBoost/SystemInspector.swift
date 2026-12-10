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

    let id = UUID()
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
}

enum SystemInspector {
    static func collect(profile: GameProfile, payloadURL: URL?) -> SystemSnapshot {
        let fm = FileManager.default
        let device = MTLCreateSystemDefaultDevice()
        let gpuName = device?.name ?? "Apple Silicon GPU"
        let supportsRT = device?.supportsRaytracing ?? false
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

        let iniCheck = profile.usesDiscoveryINI
            ? inspectGameUserSettings(url: profile.gameUserSettingsURL, supportsRT: supportsRT)
            : []
        let crashSummary = inspectLatestCrash(profile: profile)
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
            crashSummary: crashSummary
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

    static func d3dMetalCacheRootURL() -> URL? {
        guard let darwinCache = runQuickCommand("/usr/bin/getconf", args: ["DARWIN_USER_CACHE_DIR"])?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !darwinCache.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: darwinCache, isDirectory: true).appendingPathComponent("d3dm", isDirectory: true)
    }

    static func isProfileRunning(_ profile: GameProfile) -> Bool {
        let escaped = profile.executableNames
            .filter { !$0.isEmpty }
            .map { NSRegularExpression.escapedPattern(for: $0) }
        guard !escaped.isEmpty else { return false }
        let pattern = "(\(escaped.joined(separator: "|")))"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        process.arguments = ["-if", pattern]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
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
        if let vdfText = try? String(contentsOf: vdfURL, encoding: .utf8),
           !vdfText.contains("\"display_name\" \"\(profile.toolDisplayName)\"") {
            return .updateAvailable
        }

        if let payloadURL {
            if let a = sha256Hex(url: payloadURL.appendingPathComponent("bridgeboost-regions.dylib")),
               let b = sha256Hex(url: profile.installedRegionsDylibURL),
               a != b {
                return .updateAvailable
            }
            if let a = sha256Hex(url: payloadURL.appendingPathComponent("wine")),
               let b = sha256Hex(url: profile.installedWineShimURL),
               a != b {
                return .updateAvailable
            }
            if let a = sha256Hex(url: payloadURL.appendingPathComponent("runtime_loader")),
               let b = sha256Hex(url: profile.isolatedCrossOverURL.appendingPathComponent("lib/arc-nt/runtime_loader")),
               a != b {
                return .updateAvailable
            }
        }
        return .upToDate
    }

    private static func inspectGameUserSettings(url: URL, supportsRT: Bool) -> [String] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var issues: [String] = []
        if text.contains("NvReflexMode=Enabled") {
            issues.append("NvReflexMode=Enabled (can hang D3DMetal swapchain)")
        }
        if text.contains("bAntiLag2Enabled=True") {
            issues.append("bAntiLag2Enabled=True")
        }
        if !supportsRT && (text.contains("RTXGIQuality=Dynamic") || text.contains("RTXGIQuality=High")) {
            issues.append("Dynamic RTXGI enabled on non-RT GPU")
        }
        if text.contains("ResolutionSizeX=0\r") || text.contains("ResolutionSizeX=0\n") {
            issues.append("ResolutionSizeX=0 (splash exit risk)")
        }
        return issues
    }

    private static func inspectLatestCrash(profile: GameProfile) -> String? {
        if let wineText = try? String(contentsOf: profile.wineLogURL, encoding: .utf8),
           wineText.contains("Exception c0000005 in system thread") {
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
        crashSummary: String?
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
                detail: "DXR ray-tracing PSO compilation defaults to Off (D3DM_SUPPORT_DXR=0) to avoid compile crashes."
            ))
        }
        if !iniIssues.isEmpty {
            list.append(DiagnosticFinding(
                severity: .warning,
                title: "Unsafe options in GameUserSettings.ini",
                detail: iniIssues.joined(separator: " • ") + ". Use Apply Safe Defaults in Configuration."
            ))
        }
        if let wineText = try? String(contentsOf: profile.wineLogURL, encoding: .utf8),
           wineText.contains("NtProtectVirtualMemory bad pointer guarded") {
            list.append(DiagnosticFinding(
                severity: .ok,
                title: "NtProtectVirtualMemory pointer guard active",
                detail: "Intercepted invalid Wine memory-protect probe safely so startup stays stable."
            ))
        }
        if profile.enableSkinCurveByDefault,
           let skinText = try? String(contentsOf: profile.skinCurveLogURL, encoding: .utf8) {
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
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
