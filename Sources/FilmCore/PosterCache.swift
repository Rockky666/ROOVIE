import Foundation
import CryptoKit
import CoreGraphics
import ImageIO

/// An immutable decoded image can be shared between the cache actor and SwiftUI.
public final class CachedPoster: @unchecked Sendable {
    public let image: CGImage
    fileprivate init(image: CGImage) { self.image = image }
    fileprivate var memoryCost: Int { image.bytesPerRow * image.height }
}

/// NSCache synchronizes its own access. Keeping this separate lets new cells display
/// a memory hit immediately, without waiting for their asynchronous loading task.
private final class PosterMemory: @unchecked Sendable {
    let images = NSCache<NSURL, CachedPoster>()
    init() {
        images.totalCostLimit = 64 * 1_024 * 1_024
        images.countLimit = 128
    }
}

public actor PosterCache {
    public static let shared = PosterCache()
    public nonisolated static var defaultDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ROOVIE/Posters", isDirectory: true)
    }
    private nonisolated let memory = PosterMemory()
    private let directory: URL
    private let session: URLSession
    private let diskByteLimit: Int
    private var inFlight: [URL: Task<CachedPoster, Error>] = [:]

    public init(directory: URL = PosterCache.defaultDirectory,
                session: URLSession = .shared,
                diskByteLimit: Int = 256 * 1_024 * 1_024) {
        self.directory = directory
        self.session = session
        self.diskByteLimit = max(0, diskByteLimit)
    }

    public nonisolated func memoryImage(for url: URL) -> CachedPoster? {
        memory.images.object(forKey: url as NSURL)
    }

    public func image(for url: URL) async throws -> CachedPoster {
        if let cached = memoryImage(for: url) { return cached }
        if let task = inFlight[url] { return try await task.value }
        // This task belongs to the cache, not a particular cell. A disappearing cell
        // must not cancel a download another visible cell is also waiting for.
        let task = Task { try await load(url) }
        inFlight[url] = task
        defer { inFlight[url] = nil }
        return try await task.value
    }

    private func load(_ url: URL) async throws -> CachedPoster {
        let file = fileURL(for: url)
        if let data = try? Data(contentsOf: file) {
            if let poster = decode(data) {
                remember(poster, for: url)
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
                return poster
            }
            // A damaged cache entry should be fetched again rather than stay broken.
            try? FileManager.default.removeItem(at: file)
        }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            throw URLError(.unsupportedURL)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 25
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              !data.isEmpty, data.count <= 15 * 1_024 * 1_024,
              let poster = decode(data) else { throw URLError(.cannotDecodeContentData) }
        remember(poster, for: url)
        // Disk caching is optional: an unwritable cache folder must not hide a
        // successfully downloaded image or interfere with the personal collection.
        if diskByteLimit > 0, data.count <= diskByteLimit {
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
                trimDiskCache()
            } catch { /* Keep serving the decoded image from memory. */ }
        }
        return poster
    }

    private func remember(_ poster: CachedPoster, for url: URL) {
        memory.images.setObject(poster, forKey: url as NSURL, cost: poster.memoryCost)
    }
    private func fileURL(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(hash).appendingPathExtension("poster")
    }
    private func decode(_ data: Data) -> CachedPoster? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1_200
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return CachedPoster(image: image)
    }
    private func trimDiskCache() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        ) else { return }
        let entries = files.filter { $0.pathExtension == "poster" }.compactMap { file -> (URL, Int, Date)? in
            guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { return nil }
            return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var total = entries.reduce(0) { $0 + $1.1 }
        for (file, size, _) in entries where total > diskByteLimit {
            if (try? FileManager.default.removeItem(at: file)) != nil { total -= size }
        }
    }
}
