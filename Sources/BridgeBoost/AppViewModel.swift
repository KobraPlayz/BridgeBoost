import AppKit
import Foundation
import SwiftUI

struct BannerMessage: Identifiable, Equatable {
    enum Kind {
        case success, info, error
    }

    let id = UUID()
    let kind: Kind
    let text: String
}

@MainActor
final class AppViewModel: ObservableObject {
    @Published var profiles: [GameProfile]
    @Published var selectedProfileID: String
    @Published var snapshot: SystemSnapshot
    @Published var options: RuntimeOptions
    @Published var isBusy = false
    @Published var activeTaskTitle = ""
    @Published var logs: [String] = []
    @Published var banner: BannerMessage?
    @Published var showAddGameSheet = false
    @Published var confirmClearCache = false
    @Published var confirmUninstall = false
    @Published var pendingDeleteProfile: GameProfile?
    @Published var updateChannel: UpdateChannel
    @Published var updateState: UpdateCheckResult = .idle
    @Published var confirmInstallAppUpdate = false
    @Published var showOnboardingChecklist: Bool
    @Published var autoApplySafeDefaultsOnInstall: Bool

    private static let hideOnboardingKey = "bridgeboost.hideOnboardingChecklist"
    private static let autoApplySafeDefaultsKey = "bridgeboost.autoApplySafeDefaults"

    private let engine = PatchEngine()
    private let updater = AppUpdater()
    private var suppressOptionWrite = false
    private var refreshGeneration: UInt64 = 0
    private var refreshTask: Task<Void, Never>?
    var allowTerminateForSelfUpdate = false

    var availableAppUpdate: AppReleaseInfo? {
        if case .updateAvailable(let info) = updateState {
            return info
        }
        return nil
    }

    var selectedProfile: GameProfile {
        profiles.first(where: { $0.id == selectedProfileID }) ?? profiles[0]
    }

    init() {
        let loadedProfiles = ProfileStore.loadAll()
        let first = loadedProfiles[0]
        let initialSnapshot = SystemSnapshot.placeholder(profile: first)
        let savedChannel = UpdateChannel.loadSaved()
        self.profiles = loadedProfiles
        self.selectedProfileID = first.id
        self.snapshot = initialSnapshot
        self.updateChannel = savedChannel
        self.showOnboardingChecklist = !UserDefaults.standard.bool(forKey: Self.hideOnboardingKey)
        if UserDefaults.standard.object(forKey: Self.autoApplySafeDefaultsKey) == nil {
            self.autoApplySafeDefaultsOnInstall = true
        } else {
            self.autoApplySafeDefaultsOnInstall = UserDefaults.standard.bool(forKey: Self.autoApplySafeDefaultsKey)
        }
        self.options = RuntimeOptions.recommended(
            for: first,
            supportsRaytracing: initialSnapshot.supportsRaytracing
        )
        refresh()
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await self?.checkForAppUpdates(silent: true)
        }
    }

    func canRemoveProfile(_ profile: GameProfile) -> Bool {
        profiles.count > 1
    }

    func selectProfile(_ id: String) {
        guard id != selectedProfileID else { return }
        selectedProfileID = id
        banner = nil
        refresh()
    }

    func refresh() {
        refreshGeneration &+= 1
        let gen = refreshGeneration
        refreshTask?.cancel()

        let currentProfile = selectedProfile
        let payload = PatchEngine.resolvePayloadURL()
        refreshTask = Task { [weak self] in
            let (fresh, loadedOpts) = await Task.detached(priority: .userInitiated) {
                let fresh = SystemInspector.collect(profile: currentProfile, payloadURL: payload)
                let loadedOpts = RuntimeOptions.load(
                    from: currentProfile.launchScriptURL,
                    profile: currentProfile,
                    supportsRaytracing: fresh.supportsRaytracing
                )
                return (fresh, loadedOpts)
            }.value
            guard let self,
                  !Task.isCancelled,
                  self.refreshGeneration == gen,
                  self.selectedProfileID == currentProfile.id else {
                return
            }
            self.snapshot = fresh
            self.suppressOptionWrite = true
            self.options = loadedOpts
            self.suppressOptionWrite = false
        }
    }

    func addCustomProfile(title: String, appID: String, executablesText: String, installFolderName: String? = nil) {
        let cleanAppID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanAppID == GameProfile.theFinals.appID && !profiles.contains(where: { $0.id == GameProfile.theFinals.id }) {
            ProfileStore.isBuiltInFinalsHidden = false
            profiles.insert(GameProfile.theFinals, at: 0)
            selectedProfileID = GameProfile.theFinals.id
            banner = BannerMessage(kind: .info, text: "Restored verified profile \"THE FINALS\".")
            refresh()
            return
        }
        if let existing = profiles.first(where: { $0.appID == cleanAppID }) {
            selectedProfileID = existing.id
            banner = BannerMessage(kind: .info, text: "\"\(existing.title)\" (AppID \(cleanAppID)) is already in BridgeBoost.")
            refresh()
            return
        }
        let exes = executablesText
            .components(separatedBy: CharacterSet(charactersIn: ",:\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if var preset = GameProfile.verifiedPreset(forAppID: cleanAppID) {
            if !exes.isEmpty {
                preset.executableNames = exes
                preset.d3dmCacheExeNames = exes
            }
            if let installFolderName, !installFolderName.isEmpty {
                preset.steamInstallFolderName = installFolderName
            }
            profiles.append(preset)
            do {
                try ProfileStore.saveCustom(profiles)
                selectedProfileID = preset.id
                banner = BannerMessage(kind: .info, text: "Added verified profile \"\(preset.title)\". Click Install Patch to register its Steam tool.")
                refresh()
            } catch {
                banner = BannerMessage(kind: .error, text: "Failed to save profile: \(error.localizedDescription)")
            }
            return
        }
        let newProfile = GameProfile.custom(
            title: title,
            appID: cleanAppID,
            executables: exes,
            installFolderName: installFolderName,
            enableSkinCurve: false
        )
        profiles.append(newProfile)
        do {
            try ProfileStore.saveCustom(profiles)
            selectedProfileID = newProfile.id
            banner = BannerMessage(kind: .info, text: "Added custom profile \"\(newProfile.title)\". Click Install Patch to register its Steam tool.")
            refresh()
        } catch {
            banner = BannerMessage(kind: .error, text: "Failed to save profile: \(error.localizedDescription)")
        }
    }

    func requestRemoveProfile(_ profile: GameProfile) {
        guard canRemoveProfile(profile), !isBusy else { return }
        if profile.id == selectedProfileID && snapshot.gameRunning { return }
        pendingDeleteProfile = profile
    }

    func removeProfile(_ target: GameProfile) {
        guard canRemoveProfile(target) else { return }
        pendingDeleteProfile = nil
        let fm = FileManager.default
        let hasInstalledFiles = fm.fileExists(atPath: target.installedToolDirURL.path)
            || fm.fileExists(atPath: target.isolatedRuntimeDirURL.path)
        if hasInstalledFiles {
            runTask(title: "Removing \(target.title) Tool & Profile") { [engine] logger in
                try await engine.uninstallPatch(profile: target, log: logger)
            } successMessage: { [weak self] in
                Task { @MainActor in
                    self?.deleteProfileRecord(target)
                }
                return "Removed \(target.title) tool and profile from sidebar."
            }
        } else {
            deleteProfileRecord(target)
            banner = BannerMessage(kind: .info, text: "Removed \"\(target.title)\" from sidebar.")
        }
    }

    private func deleteProfileRecord(_ target: GameProfile) {
        if target.isBuiltIn {
            ProfileStore.isBuiltInFinalsHidden = true
        }
        profiles.removeAll { $0.id == target.id }
        if profiles.isEmpty {
            ProfileStore.isBuiltInFinalsHidden = false
            profiles = [GameProfile.theFinals]
        }
        try? ProfileStore.saveCustom(profiles)
        if !profiles.contains(where: { $0.id == selectedProfileID }) {
            selectedProfileID = profiles[0].id
        }
        refresh()
    }

    func installOrUpdate() {
        let prof = selectedProfile
        let opts = options
        let autoApply = autoApplySafeDefaultsOnInstall
        let supportsRT = snapshot.supportsRaytracing
        let title: String
        switch snapshot.installState {
        case .notInstalled: title = "Installing \(prof.title) Patch"
        case .updateAvailable: title = "Updating \(prof.title) Patch"
        case .upToDate, .incomplete: title = "Rebuilding \(prof.title) Patch"
        }
        runTask(title: title) { [engine] logger in
            try await engine.installOrUpdate(
                profile: prof,
                options: opts,
                autoApplySafeDefaults: autoApply,
                supportsRaytracing: supportsRT,
                log: logger
            )
        } successMessage: {
            "Patched runtime installed. Restart Steam if open, then select \"\(prof.toolDisplayName)\" under Properties → Compatibility."
        }
    }

    func verifyPreflight() {
        let prof = selectedProfile
        runTask(title: "Running Preflight for \(prof.title)") { [engine] logger in
            try await engine.runPreflight(profile: prof, log: logger)
        } successMessage: {
            "All preflight, signature, AVX=0/AVX=1, VM search, code-region, and TLS checks passed."
        }
    }

    func exportDebugBundle() {
        let prof = selectedProfile
        let snap = snapshot
        let opts = options
        runTask(title: "Exporting Diagnostic Bundle (.zip)") { [engine] logger in
            let zipURL = try await engine.exportDiagnosticBundle(profile: prof, snapshot: snap, options: opts, log: logger)
            await MainActor.run {
                NSWorkspace.shared.activateFileViewerSelecting([zipURL])
            }
        } successMessage: {
            "Saved diagnostic bundle zip to your Desktop and revealed it in Finder."
        }
    }

    func clearShaderCache() {
        let prof = selectedProfile
        runTask(title: "Clearing D3DMetal Shader Cache") { [engine] logger in
            try await engine.clearShaderCache(profile: prof, log: logger)
        } successMessage: {
            "D3DMetal shader cache cleared. It will rebuild on next launch."
        }
    }

    func applySafeGameSettings() {
        let prof = selectedProfile
        let supportsRT = snapshot.supportsRaytracing
        runTask(title: "Applying Safe GameUserSettings.ini Defaults") { [engine] logger in
            try await engine.applySafeGameSettings(profile: prof, supportsRaytracing: supportsRT, log: logger)
        } successMessage: {
            "Backed up GameUserSettings.ini and applied safe D3DMetal defaults."
        }
    }

    func applySF6BorderlessPreset() {
        let prof = selectedProfile
        runTask(title: "Setting Borderless Window for \(prof.title)") { [engine] logger in
            try await engine.applySF6BorderlessPreset(profile: prof, log: logger)
        } successMessage: {
            "Backed up config.ini and set WindowMode=BorderlessWindow."
        }
    }

    func setAutoApplySafeDefaults(_ enabled: Bool) {
        autoApplySafeDefaultsOnInstall = enabled
        UserDefaults.standard.set(enabled, forKey: Self.autoApplySafeDefaultsKey)
    }

    func dismissOnboardingChecklist() {
        showOnboardingChecklist = false
        UserDefaults.standard.set(true, forKey: Self.hideOnboardingKey)
    }

    func resetOnboardingChecklist() {
        showOnboardingChecklist = true
        UserDefaults.standard.set(false, forKey: Self.hideOnboardingKey)
    }

    func copyToolDisplayName() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(selectedProfile.toolDisplayName, forType: .string)
        banner = BannerMessage(kind: .info, text: "Copied \"\(selectedProfile.toolDisplayName)\" to clipboard.")
    }

    func handleTipAction(_ kind: GameTip.ActionKind) {
        switch kind {
        case .applySafeDefaults:
            applySafeGameSettings()
        case .applySF6Borderless:
            applySF6BorderlessPreset()
        }
    }

    func enableDevToolsSecurity() {
        runTask(title: "Enabling Developer Tools Mode") { [engine] logger in
            try await engine.enableDevToolsSecurity(log: logger)
        } successMessage: {
            "Developer Tools mode is now enabled."
        }
    }

    func uninstallPatch() {
        let prof = selectedProfile
        runTask(title: "Removing \(prof.title) Patched Runtime") { [engine] logger in
            try await engine.uninstallPatch(profile: prof, log: logger)
        } successMessage: {
            "Removed isolated runtime & Steam tool. Stock Bridgeplay and game saves remain untouched."
        }
    }

    func setUpdateChannel(_ channel: UpdateChannel) {
        guard channel != updateChannel else { return }
        updateChannel = channel
        UpdateChannel.save(channel)
        Task {
            await checkForAppUpdates(silent: false)
        }
    }

    func checkForAppUpdates(silent: Bool = false) async {
        if !silent {
            updateState = .checking
        }
        let channel = updateChannel
        let result = await updater.checkForUpdates(channel: channel)
        updateState = result
        guard !silent else { return }
        switch result {
        case .updateAvailable(let rel):
            banner = BannerMessage(
                kind: .info,
                text: "BridgeBoost \(rel.tagName) (\(rel.isPrerelease ? "Beta" : "Release")) is available."
            )
        case .upToDate(let cur, let ch):
            banner = BannerMessage(
                kind: .success,
                text: "BridgeBoost v\(cur) is up to date on the \(ch.displayName) channel."
            )
        case .noReleasesForChannel(let ch):
            banner = BannerMessage(
                kind: .info,
                text: ch == .release
                    ? "No stable Release published yet. Switch Update Channel to Beta to check pre-releases."
                    : "No pre-releases found on GitHub."
            )
        case .failed(let msg):
            banner = BannerMessage(kind: .error, text: "Update check failed: \(msg)")
        case .idle, .checking:
            break
        }
    }

    func installAppUpdate() {
        guard !isBusy, let release = availableAppUpdate else { return }
        allowTerminateForSelfUpdate = true
        runTask(title: "Updating BridgeBoost to \(release.tagName)") { [updater] logger in
            try await updater.downloadAndInstall(release: release, log: logger)
        } successMessage: {
            "Restarting BridgeBoost into \(release.tagName)..."
        }
    }

    func applyOptionsChangeIfInstalled() {
        guard !suppressOptionWrite else { return }
        guard snapshot.installState == .upToDate || snapshot.installState == .updateAvailable else { return }
        let prof = selectedProfile
        var mutableOpts = options
        if !snapshot.supportsRaytracing {
            mutableOpts.enableDXR = false
        }
        let opts = mutableOpts
        runTask(title: "Updating Launch Options") { [engine] logger in
            try await engine.updateLaunchScriptOnly(profile: prof, options: opts, log: logger)
        } successMessage: {
            opts.diagnosticCaptureMode
                ? "Diagnostic Capture Mode enabled for next launch. Reproduce the issue, then click Export Debug Bundle."
                : "Updated launch configuration."
        }
    }

    func openLogsFolder() {
        let prof = selectedProfile
        var candidates = [
            prof.wineLogURL.deletingLastPathComponent(),
            prof.steamDataURL
        ]
        if let crashDir = prof.findLatestUnrealCrashContextURL()?.deletingLastPathComponent() {
            candidates.append(crashDir)
        }
        for dir in candidates where FileManager.default.fileExists(atPath: dir.path) {
            NSWorkspace.shared.activateFileViewerSelecting([dir])
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([prof.compatRootURL])
    }

    func copyDiagnosticReport() {
        let prof = selectedProfile
        let lines = [
            "BridgeBoost Diagnostic Report",
            "Game: \(prof.title) (AppID \(prof.appID))",
            "OS: \(snapshot.macOSVersion)",
            "GPU: \(snapshot.gpuName) (Hardware RT: \(snapshot.supportsRaytracing))",
            "Rosetta 2: \(snapshot.rosettaInstalled)",
            "DevToolsSecurity: \(snapshot.devToolsEnabled)",
            "Stock Bridgeplay: \(snapshot.stockBridgeplayInstalled)",
            "Game Installed: \(snapshot.gameInstalled)",
            "Patch State: \(snapshot.installState.badgeText)",
            "Capture Mode: \(options.diagnosticCaptureMode)",
            "D3DMetal Shader Cache: \(snapshot.formattedShaderCacheSize)",
            "Findings:"
        ] + snapshot.findings.map { "- [\($0.severity.label)] \($0.title): \($0.detail)" }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(lines.joined(separator: "\n"), forType: .string)
        banner = BannerMessage(kind: .info, text: "Copied diagnostic summary to clipboard.")
    }

    func copyConsoleLogs() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(logs.joined(separator: "\n"), forType: .string)
        banner = BannerMessage(kind: .info, text: "Copied console output to clipboard.")
    }

    private func runTask(
        title: String,
        operation: @escaping @Sendable (@escaping PatchEngine.Logger) async throws -> Void,
        successMessage: @escaping () -> String
    ) {
        guard !isBusy else { return }
        isBusy = true
        activeTaskTitle = title
        banner = nil
        appendLog("==> \(title)")

        let logger: PatchEngine.Logger = { [weak self] line in
            Task { @MainActor in
                self?.appendLog(line)
            }
        }
        Task {
            do {
                try await operation(logger)
                await MainActor.run {
                    self.isBusy = false
                    self.activeTaskTitle = ""
                    self.banner = BannerMessage(kind: .success, text: successMessage())
                    self.refresh()
                }
            } catch {
                await MainActor.run {
                    self.isBusy = false
                    self.allowTerminateForSelfUpdate = false
                    self.activeTaskTitle = ""
                    self.appendLog("ERROR: \(error.localizedDescription)")
                    self.banner = BannerMessage(kind: .error, text: error.localizedDescription)
                    self.refresh()
                }
            }
        }
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        if logs.count > 1500 {
            logs.removeFirst(logs.count - 1500)
        }
    }
}
