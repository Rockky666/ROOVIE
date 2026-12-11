import XCTest
@testable import FilmCore

final class MovieDetailsTests: XCTestCase {
    private func source() -> Movie {
        var movie = Movie(id: Movie.tmdbLocalID(157336, type: .movie), name: "Old title")
        movie.tmdbID = 157336; movie.tmdbMediaType = .movie; movie.poiskkinoID = 258687
        return movie
    }
    private func clients(_ directory: URL) -> (MovieDetailsAPI, PoiskKinoAPI) {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DetailsProtocol.self]
        let session = URLSession(configuration: config)
        let poisk = PoiskKinoAPI(session: session, directory: directory)
        return (MovieDetailsAPI(tmdb: MovieAPI(session: session), poiskKino: poisk), poisk)
    }
    func testPublishesCompleteResultOnlyAfterSlowSecondAPI() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (client, _) = clients(directory)
        let published = CompletionProbe()
        let source = source()
        let task = Task {
            let movie = try await client.details(for: source, tmdbKey: "ok", poiskKinoKey: "slow")
            await published.publish(movie)
            return movie
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        let partial = await published.value
        XCTAssertNil(partial, "TMDb completion must not publish a partial card")
        let result = try await task.value
        XCTAssertEqual(result.name, "Complete TMDb title")
        XCTAssertEqual(result.rating?.kp, 8.7)
        XCTAssertEqual(result.watchPlatforms.first?.displayName, "Иви")
        XCTAssertEqual(result.id, source.id)
    }
    func testTMDbFailureNamesFailedProvider() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (client, _) = clients(directory)
        do { _ = try await client.details(for: source(), tmdbKey: "bad", poiskKinoKey: "ok"); XCTFail("Expected failure") }
        catch MovieDetailsError.tmdb(let reason) { XCTAssertTrue(reason.contains("не принят")) }
    }
    func testSecondAPIFailureCannotBeHiddenByFreshCacheAndRetrySucceeds() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (client, poisk) = clients(directory)
        _ = try await poisk.enrich(source(), key: "ok")
        do { _ = try await client.details(for: source(), tmdbKey: "ok", poiskKinoKey: "quota"); XCTFail("Cached data must not hide a failed response") }
        catch MovieDetailsError.poiskKino(let reason) { XCTAssertTrue(reason.contains("Лимит")) }
        let result = try await client.details(for: source(), tmdbKey: "ok", poiskKinoKey: "ok")
        XCTAssertEqual(result.rating?.imdb, 8.6)
        XCTAssertEqual(result.name, "Complete TMDb title")
    }
    func testMalformedSecondResponseDoesNotReturnPrimaryCard() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (client, _) = clients(directory)
        do { _ = try await client.details(for: source(), tmdbKey: "ok", poiskKinoKey: "malformed"); XCTFail("Expected failure") }
        catch MovieDetailsError.poiskKino(let reason) { XCTAssertTrue(reason.contains("прочитать")) }
    }
    func testLiveCompleteCardRequiresBothProviders() async throws {
        guard let tmdb = ProcessInfo.processInfo.environment["TMDB_TEST_TOKEN"],
              let poisk = ProcessInfo.processInfo.environment["POISKKINO_TEST_KEY"] else { throw XCTSkip("Live credentials not provided") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = MovieDetailsAPI(poiskKino: PoiskKinoAPI(directory: directory))
        let complete = try await client.details(for: source(), tmdbKey: tmdb, poiskKinoKey: poisk)
        XCTAssertGreaterThan(complete.tmdbRating ?? 0, 0)
        XCTAssertGreaterThan(complete.rating?.kp ?? 0, 0)
        XCTAssertGreaterThan(complete.rating?.imdb ?? 0, 0)
        XCTAssertNotNil(complete.poiskkinoUpdatedAt)
        XCTAssertEqual(complete.id, source().id)
    }
    func testCancellationNeverPublishesPartialCard() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (client, _) = clients(directory)
        let source = source()
        let task = Task { try await client.details(for: source, tmdbKey: "ok", poiskKinoKey: "slow") }
        try await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        do { _ = try await task.value; XCTFail("Expected cancellation") }
        catch is CancellationError {}
    }
}
private actor CompletionProbe {
    var value: Movie?
    func publish(_ movie: Movie) { value = movie }
}
private final class DetailsProtocol: URLProtocol {
    private var delivery: DispatchWorkItem?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let primary = request.url!.host == "api.themoviedb.org"
        let key = request.value(forHTTPHeaderField: primary ? "Authorization" : "X-API-KEY") ?? ""
        let status = key == "Bearer bad" ? 401 : key == "quota" ? 403 : 200
        let body = primary
            ? #"{"id":157336,"title":"Complete TMDb title","imdb_id":"tt0816692","release_date":"2014-01-01"}"#
            : key == "malformed" ? "broken JSON"
            : #"{"id":258687,"externalId":{"imdb":"tt0816692"},"rating":{"kp":8.7,"imdb":8.6},"watchability":{"items":[{"name":"Иви","url":"https://ivi.ru/watch/1"}]}}"#
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.client?.urlProtocol(self, didReceive: HTTPURLResponse(url: self.request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: Data(body.utf8))
            self.client?.urlProtocolDidFinishLoading(self)
        }
        delivery = work
        DispatchQueue.global().asyncAfter(deadline: .now() + (key == "slow" ? 0.3 : 0), execute: work)
    }
    override func stopLoading() { delivery?.cancel() }
}
