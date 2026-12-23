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

    enum CodingKeys: String, CodingKey {
        case id, appID, title, subtitle, isBuiltIn, statusBadge
        case toolID, toolDisplayName, launcherSuffix, bridgeplayBuildID
        case isolatedRootRelPath, isolatedRuntimeFolderName, steamDataFolderName
        case executableNames, d3dmCacheExeNames, steamInstallFolderName
        case enableSkinCurveByDefault, defaultLaunchArgs, usesDiscoveryINI
    }

    init(
        id: String,
        appID: String,
        title: String,
        subtitle: String,
        isBuiltIn: Bool,
        statusBadge: String,
        toolID: String,
        toolDisplayName: String,
        launcherSuffix: String,
        bridgeplayBuildID: String,
        isolatedRootRelPath: String,
        isolatedRuntimeFolderName: String,
        steamDataFolderName: String,
        executableNames: [String],
        d3dmCacheExeNames: [String],
        steamInstallFolderName: String?,
        enableSkinCurveByDefault: Bool,
        defaultLaunchArgs: [String],
        usesDiscoveryINI: Bool
    ) {
        self.id = id
        self.appID = appID
        self.title = title
        self.subtitle = subtitle
        self.isBuiltIn = isBuiltIn
        self.statusBadge = statusBadge
        self.toolID = toolID
        self.toolDisplayName = toolDisplayName
        self.launcherSuffix = launcherSuffix
        self.bridgeplayBuildID = bridgeplayBuildID
        self.isolatedRootRelPath = isolatedRootRelPath
        self.isolatedRuntimeFolderName = isolatedRuntimeFolderName
        self.steamDataFolderName = steamDataFolderName
        self.executableNames = executableNames
        self.d3dmCacheExeNames = d3dmCacheExeNames
        self.steamInstallFolderName = steamInstallFolderName
        self.enableSkinCurveByDefault = enableSkinCurveByDefault
        self.defaultLaunchArgs = defaultLaunchArgs
        self.usesDiscoveryINI = usesDiscoveryINI
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        let appID = try c.decode(String.self, forKey: .appID)
        let title = try c.decode(String.self, forKey: .title)
        let rawSlug = GameProfile.slugify(title)
        let fallbackSlug = rawSlug.isEmpty ? "game" : rawSlug

        self.id = id
        self.appID = appID
        self.title = title
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? "Custom BridgeBoost Profile • AppID \(appID)"
        self.isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        self.statusBadge = try c.decodeIfPresent(String.self, forKey: .statusBadge) ?? "Experimental"
        self.toolID = try c.decodeIfPresent(String.self, forKey: .toolID) ?? "bridgeboost-\(fallbackSlug)-\(appID)-winecx-11.17"
        self.toolDisplayName = try c.decodeIfPresent(String.self, forKey: .toolDisplayName) ?? "\(title) - BridgeBoost"
        self.launcherSuffix = try c.decodeIfPresent(String.self, forKey: .launcherSuffix) ?? "bridgeboost-\(fallbackSlug)-\(appID)"
        self.bridgeplayBuildID = try c.decodeIfPresent(String.self, forKey: .bridgeplayBuildID) ?? "winecx-11.17"
        self.isolatedRootRelPath = try c.decodeIfPresent(String.self, forKey: .isolatedRootRelPath) ?? "BridgeBoost/Games/\(fallbackSlug)-\(appID)"
        self.isolatedRuntimeFolderName = try c.decodeIfPresent(String.self, forKey: .isolatedRuntimeFolderName) ?? "Runtime-WineCX-11.17"
        self.steamDataFolderName = try c.decodeIfPresent(String.self, forKey: .steamDataFolderName) ?? "SteamData"

        let exes = try c.decodeIfPresent([String].self, forKey: .executableNames) ?? ["Game.exe"]
        let nonEmptyExes = exes.isEmpty ? ["Game.exe"] : exes
        self.executableNames = nonEmptyExes
        self.d3dmCacheExeNames = try c.decodeIfPresent([String].self, forKey: .d3dmCacheExeNames) ?? nonEmptyExes
        self.steamInstallFolderName = try c.decodeIfPresent(String.self, forKey: .steamInstallFolderName)
        self.enableSkinCurveByDefault = try c.decodeIfPresent(Bool.self, forKey: .enableSkinCurveByDefault) ?? false
        self.defaultLaunchArgs = try c.decodeIfPresent([String].self, forKey: .defaultLaunchArgs) ?? []
        self.usesDiscoveryINI = try c.decodeIfPresent(Bool.self, forKey: .usesDiscoveryINI) ?? false
    }

    static let theFinals = GameProfile(
        id: "the-finals",
        appID: "2073850",
        title: "THE FINALS",
        subtitle: "Unreal Engine 5 • Denuvo runtime_v2",
        isBuiltIn: true,
        statusBadge: "Verified",
        toolID: "notproton-finals-bridgeplay-winecx-11.17",
        toolDisplayName: "THE FINALS - BridgeBoost",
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

    static let streetFighter6Demo = GameProfile(
        id: "verified-street-fighter-6-demo",
        appID: "2154900",
        title: "Street Fighter™ 6 Demo",
        subtitle: "Capcom RE Engine • DX12 + GStreamer ASF/WMV",
        isBuiltIn: false,
        statusBadge: "Verified",
        toolID: "bridgeboost-street-fighter-6-demo-2154900-winecx-11.17",
        toolDisplayName: "Street Fighter™ 6 Demo - BridgeBoost",
        launcherSuffix: "bridgeboost-street-fighter-6-demo-2154900",
        bridgeplayBuildID: "winecx-11.17",
        isolatedRootRelPath: "BridgeBoost/Games/street-fighter-6-demo-2154900",
        isolatedRuntimeFolderName: "Runtime-WineCX-11.17",
        steamDataFolderName: "SteamData",
        executableNames: ["StreetFighter6.exe"],
        d3dmCacheExeNames: ["StreetFighter6.exe"],
        steamInstallFolderName: "Street Fighter 6 Demo",
        enableSkinCurveByDefault: false,
        defaultLaunchArgs: [],
        usesDiscoveryINI: false
    )

    static let verifiedPresets: [GameProfile] = [.theFinals, .streetFighter6Demo]

    static func verifiedPreset(forAppID appID: String) -> GameProfile? {
        let clean = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        return verifiedPresets.first { $0.appID == clean }
    }

    var isVerified: Bool {
        isBuiltIn || statusBadge == "Verified" || Self.verifiedPreset(forAppID: appID) != nil
    }

    static func custom(
        title: String,
        appID: String,
        executables: [String],
        installFolderName: String? = nil,
        enableSkinCurve: Bool = false
    ) -> GameProfile {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAppID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSlug = slugify(cleanTitle)
        let slug = rawSlug.isEmpty ? "game" : rawSlug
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
            toolID: "bridgeboost-\(slug)-\(cleanAppID)-winecx-11.17",
            toolDisplayName: "\(cleanTitle) - BridgeBoost",
            launcherSuffix: "bridgeboost-\(slug)-\(cleanAppID)",
            bridgeplayBuildID: "winecx-11.17",
            isolatedRootRelPath: "BridgeBoost/Games/\(slug)-\(cleanAppID)",
            isolatedRuntimeFolderName: "Runtime-WineCX-11.17",
            steamDataFolderName: "SteamData",
            executableNames: effectiveExes,
            d3dmCacheExeNames: effectiveExes,
            steamInstallFolderName: installFolderName,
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

    var sidebarBadge: String {
        isVerified ? "Verified" : "Experimental"
    }

    func resolveSteamInstallURL() -> URL? {
        SteamLibraryScanner.resolveInstallURL(appID: appID, fallbackFolderName: steamInstallFolderName)
    }

    var supportsSF6BorderlessPreset: Bool {
        appID == "2154900"
    }

    var gameTips: [GameTip] {
        if appID == "2073850" {
            return [
                GameTip(
                    id: "finals-overlay",
                    icon: "rectangle.on.rectangle.slash",
                    title: "Disable Steam Overlay in Steam Properties",
                    detail: "Turn off \"Enable the Steam Overlay while in-game\" for THE FINALS in Steam to avoid Metal 3/4 compositor stalls."
                ),
                GameTip(
                    id: "finals-ini",
                    icon: "slider.horizontal.3",
                    title: "Use Safe Graphics Defaults",
                    detail: "Keep NVIDIA Reflex Off, AntiLag2 Off, GI Static, and DLSS (MetalFX) enabled for smooth frame pacing and zero swapchain hangs.",
                    actionLabel: "Apply Safe Defaults",
                    actionKind: .applySafeDefaults
                )
            ]
        }
        if appID == "2154900" {
            return [
                GameTip(
                    id: "sf6-borderless",
                    icon: "macwindow",
                    title: "Use Borderless Window on Retina Displays",
                    detail: "Switch Display Mode to Borderless Window in-game or press Option + Return (⌥↩) so the viewport scales cleanly.",
                    actionLabel: "Set Borderless",
                    actionKind: .applySF6Borderless
                ),
                GameTip(
                    id: "sf6-asf",
                    icon: "film",
                    title: "WMV/ASF Cutscenes Enabled",
                    detail: "BridgeBoost bundles libgstasf.dylib (asfdemux) in your isolated runner so Capcom intro videos play without black-screen crashes."
                )
            ]
        }
        return [
            GameTip(
                id: "custom-baseline",
                icon: "flask",
                title: "Compare Against Stock Bridgeplay",
                detail: "Test on stock Bridgeplay first; if the game crashes under BridgeBoost, turn on Diagnostic Capture Mode in Diagnostics and export a redacted Debug Bundle."
            )
        ]
    }
}

struct GameTip: Identifiable, Hashable, Sendable {
    enum ActionKind: Hashable, Sendable {
        case applySafeDefaults
        case applySF6Borderless
    }

    let id: String
    let icon: String
    let title: String
    let detail: String
    var actionLabel: String? = nil
    var actionKind: ActionKind? = nil
}

enum ProfileStore {
    private static let hideBuiltInFinalsKey = "bridgeboost.hideBuiltInTheFinals"

    private static var storeURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BridgeBoost/profiles.json")
    }

    static var isBuiltInFinalsHidden: Bool {
        get { UserDefaults.standard.bool(forKey: hideBuiltInFinalsKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideBuiltInFinalsKey) }
    }

    static func loadAll() -> [GameProfile] {
        var custom: [GameProfile] = []
        let fm = FileManager.default
        if fm.fileExists(atPath: storeURL.path),
           let data = try? Data(contentsOf: storeURL) {
            var hadFailure = false
            if let rawArray = (try? JSONSerialization.jsonObject(with: data)) as? [Any] {
                let decoder = JSONDecoder()
                for item in rawArray {
                    if JSONSerialization.isValidJSONObject(item),
                       let itemData = try? JSONSerialization.data(withJSONObject: item),
                       var profile = try? decoder.decode(GameProfile.self, from: itemData) {
                        if !profile.isBuiltIn {
                            if let preset = GameProfile.verifiedPreset(forAppID: profile.appID) {
                                profile.statusBadge = "Verified"
                                if profile.subtitle.hasPrefix("Custom BridgeBoost Profile") {
                                    profile.subtitle = preset.subtitle
                                }
                            }
                            custom.append(profile)
                        }
                    } else {
                        hadFailure = true
                    }
                }
            } else {
                hadFailure = true
            }
            if hadFailure {
                let backupURL = storeURL.deletingLastPathComponent()
                    .appendingPathComponent("profiles.json.corrupt-\(Int(Date().timeIntervalSince1970))")
                if !fm.fileExists(atPath: backupURL.path) {
                    try? fm.copyItem(at: storeURL, to: backupURL)
                }
            }
        }
        var result: [GameProfile] = []
        if !isBuiltInFinalsHidden || custom.isEmpty {
            result.append(GameProfile.theFinals)
        }
        result.append(contentsOf: custom)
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
    var advertiseAVX: Bool
    var enableCodeRegions: Bool
    var enableSkinCurve: Bool

    static func recommended(
        for profile: GameProfile,
        supportsRaytracing: Bool,
        macOSMajorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    ) -> RuntimeOptions {
        RuntimeOptions(
            enableDXR: false,
            forceFullLaunch: true,
            skipOverlayShim: true,
            diagnosticCaptureMode: false,
            enableSyscallDispatch: macOSMajorVersion >= 27,
            advertiseAVX: false,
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
        if !supportsRaytracing {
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
        if contents.contains("ROSETTA_ADVERTISE_AVX:-0") {
            opts.advertiseAVX = false
        } else if contents.contains("ROSETTA_ADVERTISE_AVX:-1") {
            opts.advertiseAVX = true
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
