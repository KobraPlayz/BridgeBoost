import Foundation

struct DiscoveredSteamGame: Identifiable, Hashable, Sendable {
    var id: String { appID }
    let appID: String
    let title: String
    let installDirName: String
    let installURL: URL
    let detectedExecutables: [String]
    let allExecutables: [String]

    var isWindowsGame: Bool { !allExecutables.isEmpty }
}

enum SteamLibraryScanner {
    private static var defaultSteamRootURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Steam", isDirectory: true)
    }

    static func steamLibraryRootURLs() -> [URL] {
        let fm = FileManager.default
        var roots: [URL] = []
        var seen: Set<String> = []

        func addIfValid(_ url: URL) {
            let std = url.standardizedFileURL
            guard !seen.contains(std.path), fm.fileExists(atPath: std.path) else { return }
            seen.insert(std.path)
            roots.append(std)
        }

        let primary = defaultSteamRootURL
        addIfValid(primary)

        let vdfURL = primary.appendingPathComponent("steamapps/libraryfolders.vdf")
        if let vdfText = try? String(contentsOf: vdfURL, encoding: .utf8) {
            for line in vdfText.components(separatedBy: .newlines) {
                if let rawPath = extractVDFValue(line: line, key: "path") {
                    let unescaped = rawPath.replacingOccurrences(of: "\\\\", with: "\\")
                    addIfValid(URL(fileURLWithPath: unescaped, isDirectory: true))
                }
            }
        }
        return roots
    }

    static func resolveInstallURL(appID: String, fallbackFolderName: String?) -> URL? {
        let fm = FileManager.default
        let libraries = steamLibraryRootURLs()

        for lib in libraries {
            let steamApps = lib.appendingPathComponent("steamapps", isDirectory: true)
            let acfURL = steamApps.appendingPathComponent("appmanifest_\(appID).acf")
            if let acfText = try? String(contentsOf: acfURL, encoding: .utf8) {
                for line in acfText.components(separatedBy: .newlines) {
                    if let folder = extractVDFValue(line: line, key: "installdir"), !folder.isEmpty {
                        let candidate = steamApps.appendingPathComponent("common/\(folder)", isDirectory: true)
                        if fm.fileExists(atPath: candidate.path) {
                            return candidate
                        }
                    }
                }
            }
        }

        if let folder = fallbackFolderName, !folder.isEmpty {
            for lib in libraries {
                let candidate = lib.appendingPathComponent("steamapps/common/\(folder)", isDirectory: true)
                if fm.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        return nil
    }

    static func scanInstalledGames() -> [DiscoveredSteamGame] {
        let fm = FileManager.default
        var games: [DiscoveredSteamGame] = []
        var seenAppIDs: Set<String> = []

        for lib in steamLibraryRootURLs() {
            let steamApps = lib.appendingPathComponent("steamapps", isDirectory: true)
            guard let items = try? fm.contentsOfDirectory(
                at: steamApps,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            let manifests = items.filter {
                $0.lastPathComponent.hasPrefix("appmanifest_") && $0.pathExtension == "acf"
            }

            for acfURL in manifests {
                guard let text = try? String(contentsOf: acfURL, encoding: .utf8) else { continue }
                var appID: String?
                var name: String?
                var installDir: String?

                for line in text.components(separatedBy: .newlines) {
                    if appID == nil, let v = extractVDFValue(line: line, key: "appid") {
                        appID = v
                    } else if name == nil, let v = extractVDFValue(line: line, key: "name") {
                        name = v
                    } else if installDir == nil, let v = extractVDFValue(line: line, key: "installdir") {
                        installDir = v
                    }
                    if appID != nil && name != nil && installDir != nil { break }
                }

                guard let id = appID, !id.isEmpty,
                      let title = name, !title.isEmpty,
                      let folder = installDir, !folder.isEmpty,
                      !seenAppIDs.contains(id) else {
                    continue
                }

                let lowerTitle = title.lowercased()
                if id == "228980"
                    || lowerTitle.contains("steamworks common redistributables")
                    || lowerTitle.contains("proton")
                    || lowerTitle.contains("steam linux runtime")
                    || lowerTitle.contains("bridgeplay") {
                    continue
                }

                let gameURL = steamApps.appendingPathComponent("common/\(folder)", isDirectory: true)
                guard fm.fileExists(atPath: gameURL.path) else { continue }

                seenAppIDs.insert(id)
                let (detected, all) = discoverExecutables(in: gameURL)
                games.append(
                    DiscoveredSteamGame(
                        appID: id,
                        title: title,
                        installDirName: folder,
                        installURL: gameURL,
                        detectedExecutables: detected,
                        allExecutables: all
                    )
                )
            }
        }

        return games.sorted { lhs, rhs in
            if lhs.isWindowsGame != rhs.isWindowsGame {
                return lhs.isWindowsGame && !rhs.isWindowsGame
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    private static func discoverExecutables(in rootURL: URL) -> (detected: [String], all: [String]) {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return ([], [])
        }

        struct Candidate {
            let fileName: String
            let relPath: String
            let depth: Int
            let size: Int
            let score: Int
        }

        let noisyDirSegments = [
            "installers", "_commonredist", "commonredist", "redist", "directx",
            "dotnet", "vcredist", "prereq", "easyanticheat", "battleye",
            "crashreport", "support", "tools", "sdk", "engine/binaries"
        ]
        let noisyFileTokens = [
            "crash", "unins", "setup", "redist", "prereq", "installer",
            "updater", "webhelper", "cefsubprocess", "report", "dxsetup",
            "dotnet", "vcredist", "physx", "openal", "eosboot", "eac_",
            "start_protected", "easyanticheat", "battleye", "beclient",
            "beservice", "cleanup", "helper", "diagnostics", "telemetry",
            "launcher_helper"
        ]

        let rootComponentsCount = rootURL.standardizedFileURL.pathComponents.count
        var filtered: [Candidate] = []
        var rawAll: [Candidate] = []

        for case let fileURL as URL in enumerator {
            let comps = fileURL.standardizedFileURL.pathComponents
            let relComponents = Array(comps.dropFirst(rootComponentsCount))
            let depth = max(0, relComponents.count - 1)

            let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey])
            if vals?.isDirectory == true {
                if relComponents.count >= 4 {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard vals?.isRegularFile == true,
                  fileURL.pathExtension.caseInsensitiveCompare("exe") == .orderedSame else {
                continue
            }

            let fileName = fileURL.lastPathComponent
            let relPath = relComponents.joined(separator: "/")
            let lowerRel = relPath.lowercased()
            let lowerName = fileName.lowercased()
            let size = vals?.fileSize ?? 0

            var score = 0
            if lowerName.hasSuffix("-win64-shipping.exe") || lowerName.hasSuffix("-shipping.exe") {
                score += 100
            } else if lowerRel.contains("binaries/win64/") {
                score += 80
            }
            if depth == 0 {
                score += 50
            } else if depth == 1 {
                score += 20
            }

            let item = Candidate(fileName: fileName, relPath: relPath, depth: depth, size: size, score: score)
            rawAll.append(item)

            let hasNoisyDir = noisyDirSegments.contains { lowerRel.contains($0) }
            let hasNoisyToken = noisyFileTokens.contains { lowerName.contains($0) }
            if !hasNoisyDir && !hasNoisyToken {
                filtered.append(item)
            }
        }

        func sortedUniqueNames(_ list: [Candidate], limit: Int) -> [String] {
            let ordered = list.sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                if $0.depth != $1.depth { return $0.depth < $1.depth }
                if $0.size != $1.size { return $0.size > $1.size }
                return $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending
            }
            var seen: Set<String> = []
            var out: [String] = []
            for c in ordered {
                let key = c.fileName.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                out.append(c.fileName)
                if out.count >= limit { break }
            }
            return out
        }

        let allNames = sortedUniqueNames(rawAll, limit: 16)
        var detectedNames = sortedUniqueNames(filtered, limit: 4)
        if detectedNames.isEmpty && !allNames.isEmpty {
            let bySize = rawAll.sorted { $0.size > $1.size }
            detectedNames = sortedUniqueNames(bySize, limit: 2)
        }
        return (detectedNames, allNames)
    }

    private static func extractVDFValue(line: String, key: String) -> String? {
        let token = "\"\(key)\""
        guard let keyRange = line.range(of: token, options: [.caseInsensitive]) else {
            return nil
        }
        let prefix = line[..<keyRange.lowerBound].trimmingCharacters(in: .whitespaces)
        guard prefix.isEmpty else { return nil }
        let tail = String(line[keyRange.upperBound...])
        let parts = tail.split(separator: "\"", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        return String(parts[1])
    }
}
