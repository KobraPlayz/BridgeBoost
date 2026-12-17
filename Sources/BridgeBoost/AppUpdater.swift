import AppKit
import CryptoKit
import Foundation

enum UpdateChannel: String, CaseIterable, Identifiable, Sendable {
    case release = "release"
    case beta = "beta"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .release: return "Release (Stable)"
        case .beta: return "Beta (Pre-releases)"
        }
    }

    private static let defaultsKey = "BridgeBoost.updateChannel"

    static var defaultChannel: UpdateChannel {
        AppUpdater.currentVersionString.contains("-") ? .beta : .release
    }

    static func loadSaved() -> UpdateChannel {
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
              let channel = UpdateChannel(rawValue: raw) else {
            return defaultChannel
        }
        return channel
    }

    static func save(_ channel: UpdateChannel) {
        UserDefaults.standard.set(channel.rawValue, forKey: defaultsKey)
    }
}

struct AppVersion: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: [String]

    init?(_ raw: String) {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        let plusParts = s.split(separator: "+", maxSplits: 1)
        guard let firstPlus = plusParts.first else {
            return nil
        }
        let coreAndPre = String(firstPlus)
        let dashParts = coreAndPre.split(separator: "-", maxSplits: 1)
        guard let firstDash = dashParts.first else {
            return nil
        }
        let nums = firstDash.split(separator: ".").map { Int($0) }
        guard !nums.isEmpty, nums.allSatisfy({ $0 != nil }) else {
            return nil
        }
        self.major = nums[0] ?? 0
        self.minor = nums.count > 1 ? (nums[1] ?? 0) : 0
        self.patch = nums.count > 2 ? (nums[2] ?? 0) : 0
        if dashParts.count > 1 {
            self.prerelease = dashParts[1].split(separator: ".").map { String($0) }
        } else {
            self.prerelease = []
        }
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // A stable release (empty prerelease) is newer than a prerelease of the same version.
        if lhs.prerelease.isEmpty && rhs.prerelease.isEmpty { return false }
        if lhs.prerelease.isEmpty { return false }
        if rhs.prerelease.isEmpty { return true }

        let count = min(lhs.prerelease.count, rhs.prerelease.count)
        for idx in 0..<count {
            let a = lhs.prerelease[idx]
            let b = rhs.prerelease[idx]
            if a == b { continue }
            if let ia = Int(a), let ib = Int(b) {
                return ia < ib
            }
            if Int(a) != nil { return true }
            if Int(b) != nil { return false }
            return a.localizedStandardCompare(b) == .orderedAscending
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

struct AppReleaseInfo: Equatable, Sendable {
    let tagName: String
    let displayVersion: String
    let title: String
    let notes: String
    let isPrerelease: Bool
    let downloadURL: URL
    let htmlURL: URL
    let assetName: String
    let assetSizeBytes: Int64
    let sha256URL: URL?
}

enum UpdateCheckResult: Equatable, Sendable {
    case idle
    case checking
    case upToDate(current: String, channel: UpdateChannel)
    case updateAvailable(AppReleaseInfo)
    case noReleasesForChannel(UpdateChannel)
    case failed(String)
}

enum AppUpdaterError: LocalizedError {
    case invalidResponse
    case zipExtractionFailed(String)
    case verificationFailed(String)
    case helperLaunchFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "GitHub returned an invalid update response."
        case .zipExtractionFailed(let msg):
            return "Failed to extract update archive: \(msg)"
        case .verificationFailed(let msg):
            return "Downloaded app failed verification: \(msg)"
        case .helperLaunchFailed(let msg):
            return "Failed to start self-update installer: \(msg)"
        }
    }
}

private struct GitHubReleaseDTO: Decodable {
    struct AssetDTO: Decodable {
        let name: String
        let size: Int64
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name, size
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let htmlURL: String
    let assets: [AssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name, body, draft, prerelease, assets
        case htmlURL = "html_url"
    }
}

actor AppUpdater {
    static let repoSlug = "KobraPlayz/BridgeBoost"

    nonisolated static var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.0.2"
    }

    func checkForUpdates(channel: UpdateChannel) async -> UpdateCheckResult {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repoSlug)/releases?per_page=20") else {
            return .failed("Invalid GitHub API URL.")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("BridgeBoost/\(Self.currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("Unexpected network response.")
            }
            guard (200...299).contains(http.statusCode) else {
                return .failed("GitHub API returned HTTP \(http.statusCode).")
            }

            let releases = try JSONDecoder().decode([GitHubReleaseDTO].self, from: data)
            let filtered: [(AppVersion, AppReleaseInfo)] = releases.compactMap { dto in
                guard !dto.draft else { return nil }
                if channel == .release && dto.prerelease { return nil }
                guard let parsedVersion = AppVersion(dto.tagName),
                      let htmlURL = URL(string: dto.htmlURL),
                      let asset = dto.assets.first(where: {
                          $0.name.hasPrefix("BridgeBoost") &&
                          $0.name.hasSuffix(".zip") &&
                          $0.browserDownloadURL.hasPrefix("https://github.com/\(Self.repoSlug)/")
                      }),
                      let dlURL = URL(string: asset.browserDownloadURL) else {
                    return nil
                }

                let shaAsset = dto.assets.first(where: {
                    $0.name == "\(asset.name).sha256" &&
                    $0.browserDownloadURL.hasPrefix("https://github.com/\(Self.repoSlug)/")
                })
                let shaURL = shaAsset.flatMap { URL(string: $0.browserDownloadURL) }

                let displayVer = dto.tagName.hasPrefix("v") || dto.tagName.hasPrefix("V")
                    ? String(dto.tagName.dropFirst())
                    : dto.tagName
                let info = AppReleaseInfo(
                    tagName: dto.tagName,
                    displayVersion: displayVer,
                    title: (dto.name?.isEmpty == false ? dto.name! : "BridgeBoost \(dto.tagName)"),
                    notes: dto.body ?? "",
                    isPrerelease: dto.prerelease,
                    downloadURL: dlURL,
                    htmlURL: htmlURL,
                    assetName: asset.name,
                    assetSizeBytes: asset.size,
                    sha256URL: shaURL
                )
                return (parsedVersion, info)
            }
            .sorted { $0.0 > $1.0 }

            guard let latest = filtered.first else {
                return .noReleasesForChannel(channel)
            }
            guard let currentVer = AppVersion(Self.currentVersionString) else {
                return .updateAvailable(latest.1)
            }
            if latest.0 > currentVer {
                return .updateAvailable(latest.1)
            }
            return .upToDate(current: Self.currentVersionString, channel: channel)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func downloadAndInstall(release: AppReleaseInfo, log: @escaping PatchEngine.Logger) async throws {
        let fm = FileManager.default
        let targetApp = resolveInstallTargetURL()
        log("Target install path: \(targetApp.path)")
        log("Downloading \(release.assetName)...")

        var req = URLRequest(url: release.downloadURL, timeoutInterval: 120)
        req.setValue("BridgeBoost/\(Self.currentVersionString)", forHTTPHeaderField: "User-Agent")
        let (downloadedTmp, response) = try await URLSession.shared.download(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            try? fm.removeItem(at: downloadedTmp)
            throw AppUpdaterError.verificationFailed("Download returned HTTP \(http.statusCode).")
        }

        let workDir = fm.temporaryDirectory
            .appendingPathComponent("bridgeboost-update-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let extractDir = workDir.appendingPathComponent("extract", isDirectory: true)
        let zipLocal = workDir.appendingPathComponent(release.assetName)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        do {
            try fm.moveItem(at: downloadedTmp, to: zipLocal)
        } catch {
            try? fm.removeItem(at: workDir)
            try? fm.removeItem(at: downloadedTmp)
            throw AppUpdaterError.verificationFailed("Failed to stage downloaded archive: \(error.localizedDescription)")
        }

        if let shaURL = release.sha256URL {
            log("Verifying SHA-256 checksum...")
            var shaReq = URLRequest(url: shaURL, timeoutInterval: 30)
            shaReq.setValue("BridgeBoost/\(Self.currentVersionString)", forHTTPHeaderField: "User-Agent")
            let (shaData, shaResp) = try await URLSession.shared.data(for: shaReq)
            guard let shaHTTP = shaResp as? HTTPURLResponse,
                  (200...299).contains(shaHTTP.statusCode),
                  let shaText = String(data: shaData, encoding: .utf8),
                  let expectedHex = shaText
                      .split(whereSeparator: { $0.isWhitespace })
                      .first(where: { tok in
                          tok.count == 64 && tok.allSatisfy { $0.isHexDigit }
                      })?
                      .lowercased() else {
                try? fm.removeItem(at: workDir)
                throw AppUpdaterError.verificationFailed("Could not read valid SHA-256 sidecar from release.")
            }
            let archiveData = try Data(contentsOf: zipLocal)
            let actualHex = SHA256.hash(data: archiveData).map { String(format: "%02x", $0) }.joined()
            guard actualHex == expectedHex else {
                try? fm.removeItem(at: workDir)
                throw AppUpdaterError.verificationFailed("SHA-256 mismatch (expected \(expectedHex), got \(actualHex)).")
            }
        }

        log("Extracting archive...")
        let unzipStatus = await runSync("/usr/bin/ditto", ["-x", "-k", zipLocal.path, extractDir.path])
        guard unzipStatus.0 == 0 else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.zipExtractionFailed(unzipStatus.1)
        }

        let stagedApp = extractDir.appendingPathComponent("BridgeBoost.app", isDirectory: true)
        let stagedVals = try? stagedApp.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard fm.fileExists(atPath: stagedApp.path),
              stagedVals?.isDirectory == true,
              stagedVals?.isSymbolicLink != true else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.verificationFailed("BridgeBoost.app not found or invalid inside archive.")
        }

        let stagedPlistURL = stagedApp.appendingPathComponent("Contents/Info.plist")
        let expectedBundleID = Bundle.main.bundleIdentifier ?? "com.bridgeboost.app"
        guard let plistDict = NSDictionary(contentsOf: stagedPlistURL),
              let stagedBundleID = plistDict["CFBundleIdentifier"] as? String,
              stagedBundleID == expectedBundleID else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.verificationFailed("Downloaded bundle identifier does not match \(expectedBundleID).")
        }

        log("Verifying downloaded app bundle and unsigned Rosetta payload...")
        let verifyApp = await runSync("/usr/bin/codesign", ["--verify", "--strict", "--verbose", stagedApp.path])
        guard verifyApp.0 == 0 else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.verificationFailed("codesign check failed: \(verifyApp.1)")
        }

        let runningAppURL = Bundle.main.bundleURL
        if runningAppURL.pathExtension == "app" {
            let currentSign = await runSync("/usr/bin/codesign", ["-dv", "--verbose=4", runningAppURL.path])
            if currentSign.0 == 0, let expectedTeam = Self.extractTeamIdentifier(from: currentSign.1) {
                let stagedSign = await runSync("/usr/bin/codesign", ["-dv", "--verbose=4", stagedApp.path])
                let stagedTeam = stagedSign.0 == 0 ? Self.extractTeamIdentifier(from: stagedSign.1) : nil
                guard stagedTeam == expectedTeam else {
                    try? fm.removeItem(at: workDir)
                    throw AppUpdaterError.verificationFailed("Downloaded app Team ID mismatch (expected \(expectedTeam), got \(stagedTeam ?? "none")).")
                }
            }
        }

        let x87Payload = stagedApp.appendingPathComponent("Contents/Resources/Payload/libRuntimeRosettax87")
        guard fm.fileExists(atPath: x87Payload.path) else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.verificationFailed("Missing Payload/libRuntimeRosettax87.")
        }
        let verifyX87 = await runSync("/usr/bin/codesign", ["-dv", x87Payload.path])
        guard verifyX87.0 != 0,
              verifyX87.1.localizedCaseInsensitiveContains("not signed at all") else {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.verificationFailed("Payload/libRuntimeRosettax87 must remain unsigned.")
        }

        _ = await runSync("/usr/bin/xattr", ["-dr", "com.apple.quarantine", stagedApp.path])

        let currentPID = ProcessInfo.processInfo.processIdentifier
        let applyScript = workDir.appendingPathComponent("apply.zsh")
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Support/lsregister"
        let backupApp = targetApp.deletingLastPathComponent()
            .appendingPathComponent(".BridgeBoost.app.backup.\(UUID().uuidString.prefix(6))", isDirectory: true)

        let scriptBody = """
        #!/bin/zsh
        emulate -LR zsh
        setopt NO_UNSET

        pid=\(currentPID)
        for _ in {1..150}; do
          kill -0 "$pid" 2>/dev/null || break
          sleep 0.1
        done

        target=\(zshQuote(targetApp.path))
        staged=\(zshQuote(stagedApp.path))
        backup=\(zshQuote(backupApp.path))
        workdir=\(zshQuote(workDir.path))
        lsreg=\(zshQuote(lsregister))

        /bin/mkdir -p -- "${target:h}" || exit 1
        moved_old=0
        if [[ -e $target ]]; then
          /bin/mv -f -- "$target" "$backup" && moved_old=1 || exit 1
        fi
        if /bin/mv -f -- "$staged" "$target"; then
          (( moved_old )) && /bin/rm -rf -- "$backup" || true
        else
          (( moved_old )) && [[ ! -e $target ]] && /bin/mv -f -- "$backup" "$target" || true
          exit 1
        fi

        /usr/bin/xattr -dr com.apple.quarantine "$target" 2>/dev/null || true
        [[ -x $lsreg ]] && "$lsreg" -f "$target" >/dev/null 2>&1 || true
        /usr/bin/open "$target" >/dev/null 2>&1 || true
        /bin/rm -rf -- "$workdir" 2>/dev/null || true
        """

        try (scriptBody + "\n").write(to: applyScript, atomically: true, encoding: .utf8)
        _ = await runSync("/bin/chmod", ["755", applyScript.path])

        log("Launching updater helper and restarting BridgeBoost...")
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/zsh")
        helper.arguments = [applyScript.path]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
        } catch {
            try? fm.removeItem(at: workDir)
            throw AppUpdaterError.helperLaunchFailed(error.localizedDescription)
        }

        await MainActor.run {
            NSApp.terminate(nil)
        }
    }

    private func resolveInstallTargetURL() -> URL {
        let fm = FileManager.default
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" && !bundleURL.path.contains("/AppTranslocation/") {
            let parent = bundleURL.deletingLastPathComponent()
            if fm.isWritableFile(atPath: parent.path) {
                return bundleURL
            }
        }
        if fm.isWritableFile(atPath: "/Applications") {
            return URL(fileURLWithPath: "/Applications/BridgeBoost.app", isDirectory: true)
        }
        return fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/BridgeBoost.app", isDirectory: true)
    }

    private static func extractTeamIdentifier(from codesignOutput: String) -> String? {
        for rawLine in codesignOutput.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("TeamIdentifier=") else { continue }
            let value = String(line.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty && value.caseInsensitiveCompare("not set") != .orderedSame {
                return value
            }
            return nil
        }
        return nil
    }

    private func zshQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func runSync(_ executable: String, _ args: [String]) async -> (Int32, String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = args
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe
                do {
                    try proc.run()
                    let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    proc.waitUntilExit()
                    continuation.resume(returning: (proc.terminationStatus, out.trimmingCharacters(in: .whitespacesAndNewlines)))
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }
}
