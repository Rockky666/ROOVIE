import XCTest
import CoreGraphics
import ImageIO
@testable import FilmCore

final class PosterCacheTests: XCTestCase {
    private var directory: URL!
    private var session: URLSession!
    private var png: Data!
    private let url = URL(string: "https://posters.example/movie.jpg")!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PosterProtocol.self]
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
        let context = CGContext(data: nil, width: 2, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 3))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        png = data as Data
        PosterProtocol.reset(data: png)
    }
    override func tearDownWithError() throws {
        session.invalidateAndCancel()
        try? FileManager.default.removeItem(at: directory)
    }
    func testScrollingReusesDecodedImageAndRelaunchUsesDiskWithoutNetwork() async throws {
        let cache = PosterCache(directory: directory, session: session)
        let first = try await cache.image(for: url)
        let second = try await cache.image(for: url)
        XCTAssertTrue(first === second)
        XCTAssertTrue(cache.memoryImage(for: url) === first)
        XCTAssertEqual(PosterProtocol.requestCount, 1)
        XCTAssertEqual(try files().count, 1)

        // Simulate a new app process while its network is unavailable.
        PosterProtocol.respond(with: Data(), status: 503)
        let relaunched = PosterCache(directory: directory, session: session)
        let offline = try await relaunched.image(for: url)
        XCTAssertEqual(offline.image.width, first.image.width)
        XCTAssertEqual(offline.image.height, first.image.height)
        XCTAssertEqual(PosterProtocol.requestCount, 1, "A disk hit must not contact the poster server")
    }
    func testConcurrentCellsShareOneDownload() async throws {
        let cache = PosterCache(directory: directory, session: session)
        let images = try await withThrowingTaskGroup(of: CachedPoster.self) { group in
            for _ in 0..<8 { group.addTask { try await cache.image(for: self.url) } }
            var values: [CachedPoster] = []
            for try await image in group { values.append(image) }
            return values
        }
        XCTAssertEqual(images.count, 8)
        XCTAssertTrue(images.allSatisfy { $0 === images.first })
        XCTAssertEqual(PosterProtocol.requestCount, 1)
    }
    func testCorruptedDiskEntryIsReplaced() async throws {
        let cache = PosterCache(directory: directory, session: session)
        _ = try await cache.image(for: url)
        let file = try XCTUnwrap(files().first)
        try Data("corrupt".utf8).write(to: file)
        let relaunched = PosterCache(directory: directory, session: session)
        _ = try await relaunched.image(for: url)
        XCTAssertEqual(PosterProtocol.requestCount, 2)
        XCTAssertEqual(try Data(contentsOf: file), png)
    }
    func testFailedOrNonImageResponsesAreNotCachedAndCanRetry() async throws {
        let cache = PosterCache(directory: directory, session: session)
        PosterProtocol.respond(with: png, status: 503)
        do { _ = try await cache.image(for: url); XCTFail("HTTP error should fail") } catch {}
        XCTAssertNil(cache.memoryImage(for: url))
        PosterProtocol.respond(with: Data("<html>Error</html>".utf8), status: 200)
        do { _ = try await cache.image(for: url); XCTFail("HTML should not be cached as an image") } catch {}
        XCTAssertNil(cache.memoryImage(for: url))
        PosterProtocol.respond(with: png, status: 200)
        _ = try await cache.image(for: url)
        XCTAssertEqual(PosterProtocol.requestCount, 3)
        XCTAssertEqual(try files().count, 1)
    }
    func testDiskLimitEvictsTheLeastRecentlyUsedPoster() async throws {
        let limit = png.count + 10
        let cache = PosterCache(directory: directory, session: session, diskByteLimit: limit)
        _ = try await cache.image(for: url)
        let oldest = try XCTUnwrap(files().first)
        try FileManager.default.setAttributes([.modificationDate: Date.distantPast], ofItemAtPath: oldest.path)
        let other = URL(string: "https://posters.example/another.jpg")!
        _ = try await cache.image(for: other)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldest.path))
        XCTAssertEqual(try files().count, 1)
        let total = try files().reduce(0) { try $0 + Data(contentsOf: $1).count }
        XCTAssertLessThanOrEqual(total, limit)
        let relaunched = PosterCache(directory: directory, session: session, diskByteLimit: limit)
        _ = try await relaunched.image(for: other)
        XCTAssertEqual(PosterProtocol.requestCount, 2)
    }
    func testUnwritableCacheLocationStillDisplaysAndRemembersImage() async throws {
        try Data("not a directory".utf8).write(to: directory)
        let cache = PosterCache(directory: directory, session: session)
        let first = try await cache.image(for: url)
        let second = try await cache.image(for: url)
        XCTAssertTrue(first === second)
        XCTAssertEqual(PosterProtocol.requestCount, 1)
    }
    private func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "poster" }
    }
}

private final class PosterProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var count = 0
    private static var data = Data()
    private static var status = 200
    private let stopLock = NSLock()
    private var stopped = false
    static var requestCount: Int { lock.lock(); defer { lock.unlock() }; return count }
    static func reset(data: Data) {
        lock.lock(); defer { lock.unlock() }
        self.data = data; self.status = 200; count = 0
    }
    static func respond(with data: Data, status: Int) {
        lock.lock(); defer { lock.unlock() }
        self.data = data; self.status = status
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        Self.count += 1
        let data = Self.data; let status = Self.status
        Self.lock.unlock()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.03) { [self] in
            stopLock.lock(); let cancelled = stopped; stopLock.unlock()
            guard !cancelled else { return }
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                           headerFields: ["Content-Type": "image/png", "Cache-Control": "no-store"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { stopLock.lock(); stopped = true; stopLock.unlock() }
}
