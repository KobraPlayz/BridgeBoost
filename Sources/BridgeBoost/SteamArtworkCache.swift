import AppKit
import Foundation
import SwiftUI

enum SteamArtworkKind: String, Sendable {
    case cover
    case header
    case hero

    var localCandidateFilenames: [String] {
        switch self {
        case .cover:
            return ["library_600x900.jpg", "library_capsule.jpg", "library_header.jpg", "header.jpg"]
        case .header:
            return ["library_header.jpg", "header.jpg", "capsule_231x87.jpg"]
        case .hero:
            return ["library_hero.jpg", "library_header.jpg", "header.jpg"]
        }
    }

    var remoteCandidateFilenames: [String] {
        switch self {
        case .cover:
            return ["library_600x900_2x.jpg", "library_600x900.jpg", "header.jpg"]
        case .header:
            return ["header.jpg", "capsule_231x87.jpg"]
        case .hero:
            return ["library_hero.jpg", "header.jpg"]
        }
    }
}

actor SteamArtworkCache {
    static let shared = SteamArtworkCache()

    private var dataCache: [String: Data] = [:]
    private var missedKeys: Set<String> = []
    private var inFlight: [String: Task<Data?, Never>] = [:]

    func fetchArtworkData(appID: String, kind: SteamArtworkKind) async -> Data? {
        let cleanID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanID.isEmpty, cleanID.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        let key = "\(cleanID)-\(kind.rawValue)"

        if let cached = dataCache[key] {
            return cached
        }
        if missedKeys.contains(key) {
            return nil
        }
        if let existingTask = inFlight[key] {
            return await existingTask.value
        }

        let task = Task<Data?, Never> {
            await Self.resolveData(appID: cleanID, kind: kind)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil

        if let result {
            dataCache[key] = result
        } else {
            missedKeys.insert(key)
        }
        return result
    }

    private static func resolveData(appID: String, kind: SteamArtworkKind) async -> Data? {
        if let localSteamData = loadFromSteamLibraryCache(appID: appID, kind: kind) {
            return localSteamData
        }

        let cacheFileURL = diskCacheURL(appID: appID, kind: kind)
        if let diskData = try? Data(contentsOf: cacheFileURL), isValidImageData(diskData) {
            return diskData
        }

        for filename in kind.remoteCandidateFilenames {
            guard let url = URL(string: "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/\(appID)/\(filename)") else {
                continue
            }
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            request.setValue("BridgeBoost/1.0", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse,
                      http.statusCode == 200,
                      isValidImageData(data) else {
                    continue
                }
                let cacheDir = cacheFileURL.deletingLastPathComponent()
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                try? data.write(to: cacheFileURL, options: .atomic)
                return data
            } catch {
                continue
            }
        }
        return nil
    }

    private static func loadFromSteamLibraryCache(appID: String, kind: SteamArtworkKind) -> Data? {
        let fm = FileManager.default
        let appCacheDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Steam/appcache/librarycache/\(appID)", isDirectory: true)
        guard fm.fileExists(atPath: appCacheDir.path) else {
            return nil
        }

        let subdirs: [URL] = (try? fm.contentsOfDirectory(
            at: appCacheDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ))?.filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        } ?? []

        for filename in kind.localCandidateFilenames {
            let direct = appCacheDir.appendingPathComponent(filename)
            if let data = try? Data(contentsOf: direct), isValidImageData(data) {
                return data
            }
            for subdir in subdirs {
                let nested = subdir.appendingPathComponent(filename)
                if let data = try? Data(contentsOf: nested), isValidImageData(data) {
                    return data
                }
            }
        }
        return nil
    }

    private static func diskCacheURL(appID: String, kind: SteamArtworkKind) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BridgeBoost/ArtworkCache", isDirectory: true)
            .appendingPathComponent("\(appID)-\(kind.rawValue).img")
    }

    private static func isValidImageData(_ data: Data) -> Bool {
        guard !data.isEmpty, let rep = NSBitmapImageRep(data: data) else {
            return false
        }
        return rep.pixelsWide > 0 && rep.pixelsHigh > 0
    }
}

@MainActor
private final class SteamArtworkMemoryStore {
    static let shared = SteamArtworkMemoryStore()
    private var images: [String: NSImage] = [:]

    func image(for appID: String, kind: SteamArtworkKind) -> NSImage? {
        images["\(appID)-\(kind.rawValue)"]
    }

    func store(_ image: NSImage, for appID: String, kind: SteamArtworkKind) {
        images["\(appID)-\(kind.rawValue)"] = image
    }
}

struct SteamArtworkView<Placeholder: View>: View {
    let appID: String
    let kind: SteamArtworkKind
    let placeholder: () -> Placeholder

    @State private var loadedImage: NSImage?

    init(
        appID: String,
        kind: SteamArtworkKind,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.appID = appID
        self.kind = kind
        self.placeholder = placeholder
        self._loadedImage = State(initialValue: SteamArtworkMemoryStore.shared.image(for: appID, kind: kind))
    }

    var body: some View {
        Group {
            if let image = loadedImage ?? SteamArtworkMemoryStore.shared.image(for: appID, kind: kind) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder()
            }
        }
        .task(id: "\(appID)-\(kind.rawValue)") {
            if let cached = SteamArtworkMemoryStore.shared.image(for: appID, kind: kind) {
                loadedImage = cached
                return
            }
            loadedImage = nil
            if let data = await SteamArtworkCache.shared.fetchArtworkData(appID: appID, kind: kind),
               let img = NSImage(data: data) {
                SteamArtworkMemoryStore.shared.store(img, for: appID, kind: kind)
                loadedImage = img
            }
        }
    }
}
