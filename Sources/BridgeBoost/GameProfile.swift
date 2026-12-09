import Foundation
import Metal

struct GameProfile: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let appID: String
    var title: String
    var subtitle: String
    let isBuiltIn: Bool
    var statusBadge: String
    let toolID: String
    var toolDisplayName: String
    let launcherSuffix: String
    let bridgeplayBuildID: String
    let isolatedRootRelPath: String
    let isolatedRuntimeFolderName: String
    let steamDataFolderName: String
    var executableNames: [String]
    var d3dmCacheExeNames: [String]
    var steamInstallFolderName: String?
    var enableSkinCurveByDefault: Bool
    var defaultLaunchArgs: [String]
    var usesDiscoveryINI: Bool

    static let theFinals = GameProfile(
        id: "the-finals",
        appID: "2073850",
        title: "THE FINALS",
        subtitle: "Unreal Engine 5 • Denuvo runtime_v2",
        isBuiltIn: true,
        statusBadge: "Verified",
        toolID: "notproton-finals-bridgeplay-winecx-11.17",
        toolDisplayName: "THE FINALS - Bridgeplay Patched",
        launcherSuffix: "finals-bridgeplay-patched",
        bridgeplayBuildID: "winecx-11.17",
        isolatedRootRelPath: "THE FINALS Compatibility",
        isolatedRuntimeFolderName: "Bridgeplay-WineCX-11.17-0.1.0-alpha12.4",
        steamDataFolderName: "SteamData-Bridgeplay-WineCX-11.17",
        executableNames: ["Discovery.exe", "Discovery-d.exe", "Discovery-e.exe"],
        d3dmCacheExeNames: ["Discovery.exe", "Discovery-d.exe", "Discovery-e.exe"],
        steamInstallFolderName: "The Finals",
        enableSkinCurveByDefault: true,
        defaultLaunchArgs: ["-culture=en"],
        usesDiscoveryINI: true
    )

    static func custom(
        title: String,
        appID: String,
        executables: [String],
        enableSkinCurve: Bool = false
    ) -> GameProfile {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAppID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        let slug = slugify(cleanTitle.isEmpty ? "game-\(cleanAppID)" : cleanTitle)
        let normExes = executables
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let effectiveExes = normExes.isEmpty ? ["Game.exe"] : normExes

        return GameProfile(
            id: "custom-\(slug)-\(cleanAppID)-\(UUID().uuidString.prefix(4).lowercased())",
            appID: cleanAppID,
            title: cleanTitle,
            subtitle: "Custom BridgeBoost Profile • AppID \(cleanAppID)",
            isBuiltIn: false,
            statusBadge: "Experimental",
            toolID: "bridgeboost-\(slug)-winecx-11.17",
            toolDisplayName: "\(cleanTitle) - BridgeBoost",
            launcherSuffix: "bridgeboost-\(slug)",
            bridgeplayBuildID: "winecx-11.17",
            isolatedRootRelPath: "BridgeBoost/Games/\(slug)-\(cleanAppID)",
            isolatedRuntimeFolderName: "Runtime-WineCX-11.17",
            steamDataFolderName: "SteamData",
            executableNames: effectiveExes,
            d3dmCacheExeNames: effectiveExes,
            steamInstallFolderName: nil,
            enableSkinCurveByDefault: enableSkinCurve,
            defaultLaunchArgs: [],
            usesDiscoveryINI: false
        )
    }

    private static func slugify(_ input: String) -> String {
        let allowed = CharacterSet.alphanumerics
        var out = ""
        var prevDash = false
        for scalar in input.lowercased().unicodeScalars {
            if allowed.contains(scalar) {
                out.unicodeScalars.append(scalar)
                prevDash = false
            } else if !prevDash && !out.isEmpty {
                out.append("-")
                prevDash = true
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    var homeURL: URL { FileManager.default.homeDirectoryForCurrentUser }
    var appSupportURL: URL { homeURL.appendingPathComponent("Library/Application Support", isDirectory: true) }
    var bridgeBoostRootURL: URL { appSupportURL.appendingPathComponent("BridgeBoost", isDirectory: true) }
    var steamRootURL: URL { appSupportURL.appendingPathComponent("Steam", isDirectory: true) }
    var steamAppsURL: URL { steamRootURL.appendingPathComponent("steamapps", isDirectory: true) }

    var compatRootURL: URL { appSupportURL.appendingPathComponent(isolatedRootRelPath, isDirectory: true) }
    var isolatedRuntimeDirURL: URL { compatRootURL.appendingPathComponent(isolatedRuntimeFolderName, isDirectory: true) }
    var isolatedCrossOverURL: URL { isolatedRuntimeDirURL.appendingPathComponent("CrossOver", isDirectory: true) }
    var isolatedCrossOverShellExpr: String {
        "$HOME/Library/Application Support/\(isolatedRootRelPath)/\(isolatedRuntimeFolderName)/CrossOver"
    }

    var steamDataURL: URL { compatRootURL.appendingPathComponent(steamDataFolderName, isDirectory: true) }
    var steamDataShellExpr: String {
        "$HOME/Library/Application Support/\(isolatedRootRelPath)/\(steamDataFolderName)"
    }

    var compatToolsRootURL: URL { steamRootURL.appendingPathComponent("compatibilitytools.d", isDirectory: true) }
    var installedToolDirURL: URL { compatToolsRootURL.appendingPathComponent(toolID, isDirectory: true) }
    var launchScriptURL: URL { installedToolDirURL.appendingPathComponent("bridgeboost-run") }
    var legacyFinalsRunURL: URL { installedToolDirURL.appendingPathComponent("finals-run") }
    var installedRegionsDylibURL: URL { isolatedCrossOverURL.appendingPathComponent("lib/arc-preview/bridgeboost-regions.dylib") }
    var legacyRegionsDylibURL: URL { isolatedCrossOverURL.appendingPathComponent("lib/arc-preview/finals-regions.dylib") }
    var installedWineShimURL: URL { isolatedCrossOverURL.appendingPathComponent("lib/wine/x86_64-unix/wine") }

    var stockBridgeplayRunnerURL: URL {
        appSupportURL.appendingPathComponent("bridgeplay/runners/crossover-\(bridgeplayBuildID)/CrossOver", isDirectory: true)
    }
    var stockBridgeplayToolURL: URL {
        compatToolsRootURL.appendingPathComponent("bridgeplay-proton-\(bridgeplayBuildID)", isDirectory: true)
    }
    var stockBridgeplayRunURL: URL { stockBridgeplayToolURL.appendingPathComponent("run") }

    var wineLogURL: URL {
        appSupportURL.appendingPathComponent("bridgeplay/launchers/\(appID)-\(launcherSuffix)/bridgeplay-wine.log")
    }
    var bridgeplayRunLogURL: URL { steamDataURL.appendingPathComponent("bridgeplay-run.log") }
    var skinCurveLogURL: URL { steamDataURL.appendingPathComponent("finals-skin-curve.log") }
    var appDataLocalURL: URL {
        steamDataURL.appendingPathComponent("pfx/drive_c/users/steamuser/AppData/Local", isDirectory: true)
    }
    var discoverySavedURL: URL {
        appDataLocalURL.appendingPathComponent("Discovery/Saved", isDirectory: true)
    }
    var gameUserSettingsURL: URL {
        discoverySavedURL.appendingPathComponent("Config/WindowsClient/GameUserSettings.ini")
    }
    var crashesDirURL: URL { discoverySavedURL.appendingPathComponent("Crashes", isDirectory: true) }

    func findLatestUnrealCrashContextURL() -> URL? {
        let fm = FileManager.default
        guard let subdirs = try? fm.contentsOfDirectory(
            at: appDataLocalURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var candidates: [(Date, URL)] = []
        for dir in subdirs {
            let crashes = dir.appendingPathComponent("Saved/Crashes", isDirectory: true)
            guard let crashFolders = try? fm.contentsOfDirectory(
                at: crashes,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            for folder in crashFolders {
                let xml = folder.appendingPathComponent("CrashContext.runtime-xml")
                guard fm.fileExists(atPath: xml.path) else { continue }
                let mtime = (try? xml.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                candidates.append((mtime, xml))
            }
        }
        return candidates.sorted { $0.0 > $1.0 }.first?.1
    }

    var optInExesEnvValue: String {
        executableNames.joined(separator: ":")
    }

    func resolveSteamInstallURL() -> URL? {
        let fm = FileManager.default
        let acfURL = steamAppsURL.appendingPathComponent("appmanifest_\(appID).acf")
        if let acfText = try? String(contentsOf: acfURL, encoding: .utf8) {
            for line in acfText.components(separatedBy: .newlines) {
                if let range = line.range(of: "\"installdir\"") {
                    let tail = String(line[range.upperBound...])
                    let parts = tail.split(separator: "\"", omittingEmptySubsequences: false)
                    if parts.count >= 2 {
                        let folder = String(parts[1])
                        let candidate = steamAppsURL.appendingPathComponent("common/\(folder)", isDirectory: true)
                        if fm.fileExists(atPath: candidate.path) {
                            return candidate
                        }
                    }
                }
            }
        }
        if let folder = steamInstallFolderName {
            let candidate = steamAppsURL.appendingPathComponent("common/\(folder)", isDirectory: true)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }
}

enum ProfileStore {
    private static var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BridgeBoost/profiles.json")
    }

    static func loadAll() -> [GameProfile] {
        var result = [GameProfile.theFinals]
        guard let data = try? Data(contentsOf: storeURL),
              let custom = try? JSONDecoder().decode([GameProfile].self, from: data) else {
            return result
        }
        for profile in custom where !profile.isBuiltIn {
            result.append(profile)
        }
        return result
    }

    static func saveCustom(_ profiles: [GameProfile]) throws {
        let custom = profiles.filter { !$0.isBuiltIn }
        let fm = FileManager.default
        try fm.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(custom)
        try data.write(to: storeURL, options: .atomic)
    }
}

struct RuntimeOptions: Equatable, Sendable {
    var enableDXR: Bool
    var forceFullLaunch: Bool
    var skipOverlayShim: Bool
    var diagnosticCaptureMode: Bool
    var enableSyscallDispatch: Bool
    var enableCodeRegions: Bool
    var enableSkinCurve: Bool

    static func recommended(
        for profile: GameProfile,
        supportsRaytracing: Bool,
        macOSMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    ) -> RuntimeOptions {
        RuntimeOptions(
            enableDXR: supportsRaytracing,
            forceFullLaunch: true,
            skipOverlayShim: true,
            diagnosticCaptureMode: false,
            enableSyscallDispatch: macOSMajorVersion >= 27,
            enableCodeRegions: true,
            enableSkinCurve: profile.enableSkinCurveByDefault
        )
    }

    static func load(from launchScriptURL: URL, profile: GameProfile, supportsRaytracing: Bool) -> RuntimeOptions {
        var opts = RuntimeOptions.recommended(for: profile, supportsRaytracing: supportsRaytracing)
        let contents = (try? String(contentsOf: launchScriptURL, encoding: .utf8))
            ?? (try? String(contentsOf: profile.legacyFinalsRunURL, encoding: .utf8))
        guard let contents else {
            return opts
        }
        if contents.contains("D3DM_SUPPORT_DXR:-1") {
            opts.enableDXR = true
        } else if contents.contains("D3DM_SUPPORT_DXR:-0") {
            opts.enableDXR = false
        }
        if contents.contains("BRIDGEPLAY_FULL_LAUNCH:-0") {
            opts.forceFullLaunch = false
        } else if contents.contains("BRIDGEPLAY_FULL_LAUNCH:-1") {
            opts.forceFullLaunch = true
        }
        if contents.contains("ARC_WINE_SYSCALL_DISPATCH:-0") {
            opts.enableSyscallDispatch = false
        } else if contents.contains("ARC_WINE_SYSCALL_DISPATCH:-1") {
            opts.enableSyscallDispatch = true
        }
        if contents.contains("ARC_PREVIEW_CODE_REGIONS:-0") {
            opts.enableCodeRegions = false
        } else if contents.contains("ARC_PREVIEW_CODE_REGIONS:-1") {
            opts.enableCodeRegions = true
        }
        if contents.contains("BRIDGEBOOST_AUTO_SKIP_OVERLAY_SHIM:-0") || contents.contains("FINALS_AUTO_SKIP_OVERLAY_SHIM:-0") {
            opts.skipOverlayShim = false
        } else if contents.contains("BRIDGEBOOST_SKIP_OVERLAY_SHIM=1") || contents.contains("FINALS_SKIP_OVERLAY_SHIM=1") {
            opts.skipOverlayShim = true
        }
        opts.diagnosticCaptureMode = contents.contains("BRIDGEBOOST_DYLD_DIAG:-1")
            || contents.contains("FINALS_DYLD_DIAG:-1")
            || contents.contains("WINEDEBUG:-err+all")
        opts.enableSkinCurve = contents.contains("lib/finals-skin-curve/env.zsh")
        return opts
    }
}
