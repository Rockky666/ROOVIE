import XCTest
@testable import FilmCore

final class PoiskKinoTests: XCTestCase {
    private func api(_ directory: URL) -> PoiskKinoAPI {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [PoiskProtocol.self]
        return PoiskKinoAPI(session: URLSession(configuration: config), directory: directory)
    }
    private func movie() -> Movie {
        var result = Movie(id: Movie.tmdbLocalID(157336, type: .movie), name: "TMDb title", year: 2014)
        result.tmdbID = 157336; result.tmdbMediaType = .movie; result.imdbID = "tt0816692"
        result.description = "TMDb description"; result.tmdbRating = 8.5
        return result
    }
    func testSupplementUsesIMDbLookupAndPreservesTMDbMetadata() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = movie()
        let enriched = try await api(directory).enrich(source, key: "test")
        XCTAssertEqual(enriched.rating?.kp, 8.7); XCTAssertEqual(enriched.rating?.imdb, 8.6)
        XCTAssertEqual(enriched.poiskkinoID, 258687)
        XCTAssertEqual(enriched.watchPlatforms.first?.destinationURL?.host, "ivi.ru")
        XCTAssertEqual(enriched.id, source.id); XCTAssertEqual(enriched.tmdbID, source.tmdbID)
        XCTAssertEqual(enriched.description, source.description); XCTAssertEqual(enriched.name, source.name)
        XCTAssertEqual(enriched.tmdbRating, 8.5)
        let restored = try await api(directory).enrich(source, key: "", force: false)
        XCTAssertEqual(restored.watchPlatforms, enriched.watchPlatforms, "Fresh disk cache works without a key or network")
        XCTAssertEqual(restored.rating, enriched.rating)
        var entry = LibraryEntry(movie: enriched, status: .watched)
        entry.simpleRating = 11; entry.notes = "Keep"; entry.episodeProgress = EpisodeProgress(season: 2, episode: 3)
        let repository = LibraryRepository(fileURL: directory.appendingPathComponent("library.json"))
        let saved = try repository.decode(repository.encode(LibraryDocument(entries: [entry])))
        XCTAssertEqual(saved.entries[0].movie.poiskkinoID, 258687)
        XCTAssertEqual(saved.entries[0].notes, "Keep"); XCTAssertEqual(saved.averageWatchedRating, 10)
        XCTAssertEqual(saved.entries[0].episodeProgress, entry.episodeProgress)
    }
    func testTMDbLookupDoesNotConfuseTVAndMovieIDs() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var source = movie(); source.imdbID = nil
        let result = try await api(directory).enrich(source, key: "test")
        XCTAssertEqual(result.poiskkinoID, 258687)
        source.tmdbMediaType = .tv; source.isSeries = true
        do { _ = try await api(directory).enrich(source, key: "test"); XCTFail("Should refuse a mismatching media type") }
        catch PoiskKinoError.notFound {}
    }
    func testKnownKPIdentifierAndWrongIMDbAreValidated() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var source = movie(); source.poiskkinoID = 258687
        let result = try await api(directory).enrich(source, key: "test")
        XCTAssertEqual(result.rating?.imdb, 8.6)
        source.imdbID = "tt9999"
        do { _ = try await api(directory).enrich(source, key: "test", force: true); XCTFail("Must reject an identity mismatch") }
        catch PoiskKinoError.notFound {}
    }
    func testQuotaFailureDoesNotEraseCachedSupplement() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = movie(), client = api(directory)
        let first = try await client.enrich(source, key: "test")
        do { _ = try await client.enrich(source, key: "quota", force: true); XCTFail("Expected quota") }
        catch PoiskKinoError.limit {}
        let retained = await client.cached(for: source)
        XCTAssertEqual(retained?.rating, first.rating)
        XCTAssertEqual(retained?.applying(to: source).watchPlatforms, first.watchPlatforms)
    }
    func testLivePoiskKinoRatingsAndPlatforms() async throws {
        guard let key = ProcessInfo.processInfo.environment["POISKKINO_TEST_KEY"] else { throw XCTSkip("Live PoiskKino credential not provided") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let enriched = try await PoiskKinoAPI(directory: directory).enrich(movie(), key: key)
        XCTAssertEqual(enriched.poiskkinoID, 258687)
        XCTAssertGreaterThan(enriched.rating?.kp ?? 0, 0); XCTAssertGreaterThan(enriched.rating?.imdb ?? 0, 0)
        let platforms = try await PoiskKinoAPI(directory: directory).enrich(Movie(id: 535341), key: key)
        XCTAssertNotNil(platforms.watchability)
    }
}
private final class PoiskProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        XCTAssertEqual(url.host, "api.poiskkino.dev")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let quota = request.value(forHTTPHeaderField: "X-API-KEY") == "quota"
        let body: String
        if url.path == "/v1.5/movie" {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            XCTAssertTrue(query.contains(.init(name: "externalId.imdb", value: "tt0816692")) || query.contains(.init(name: "externalId.tmdb", value: "157336")))
            // Actual list responses omit externalId and watchability. Verify the full matched card next.
            body = #"{"docs":[{"id":258687,"isSeries":false}]}"#
        } else {
            XCTAssertEqual(url.path, "/v1.5/movie/258687")
            body = #"{"id":258687,"isSeries":false,"externalId":{"imdb":"tt0816692","tmdb":157336},"rating":{"kp":8.7,"imdb":8.6},"votes":{"kp":100},"watchability":{"items":[{"name":"Иви","url":"https://ivi.ru/watch/1"}]}}"#
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: quota ? 403 : 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
