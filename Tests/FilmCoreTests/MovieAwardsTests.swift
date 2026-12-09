import XCTest
@testable import FilmCore

final class MovieAwardsTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json")))
    }
    func testRealFilmInformationAndCardAwardsDecode() throws {
        let movie = try JSONDecoder().decode(Movie.self, from: data("movie-information-fixture"))
        XCTAssertEqual(movie.id, 258687)
        XCTAssertEqual(movie.budget?.value, 165_000_000)
        XCTAssertEqual(movie.fees?.world?.value, 773_889_028)
        XCTAssertNotNil(movie.budget?.formatted)
        XCTAssertEqual(MoviePremiere.displayDate(movie.premiere?.russia), "6 ноября 2014")
        XCTAssertTrue(movie.persons?.contains { $0.enProfession == "composer" } ?? false)
        XCTAssertNotNil(movie.persons?.first?.photo)
        XCTAssertEqual(movie.awards?.count, 5)
        XCTAssertEqual(movie.awards?.first?.groupID, "oscar", "Card data has titles without slugs; resolve them through the catalog")
        XCTAssertFalse(AwardCatalog.definitions.isEmpty)
        XCTAssertEqual(Set(AwardCatalog.definitions.map(\.slug)).count, 24)
        XCTAssertNil(MoviePremiere.displayDate("unknown"))
        XCTAssertNil(MoviePremiere.displayDate("2026-99-99"))
    }
    func testWinsAndNominationsRemainDistinctAndHaveActualAwardImages() throws {
        let page = try JSONDecoder().decode(MovieAwardsPage.self, from: data("movie-awards-fixture"))
        let snapshot = MovieAwardsSnapshot(movieID: 258687, items: page.docs)
        XCTAssertEqual(snapshot.wins, 9)
        XCTAssertEqual(snapshot.nominations, 13)
        XCTAssertEqual(snapshot.groups.count, 5)
        let oscar = try XCTUnwrap(snapshot.groups.first { $0.id == "oscar" })
        XCTAssertEqual(snapshot.groups.first?.id, "oscar")
        XCTAssertEqual(oscar.wins, 1); XCTAssertEqual(oscar.nominations, 4)
        XCTAssertEqual(oscar.years, "2015")
        XCTAssertTrue(oscar.logoURL?.absoluteString.contains("award-oscar") ?? false)
        XCTAssertEqual(oscar.items.first?.resultTitle, "Победа")
        XCTAssertTrue(oscar.items.contains { $0.category == "Лучшие визуальные эффекты" && $0.winning == true })
    }
    func testAwardCarouselShowsOnlyConfirmedWins() throws {
        let page = try JSONDecoder().decode(MovieAwardsPage.self, from: data("movie-awards-fixture"))
        var snapshot = MovieAwardsSnapshot(movieID: 258687, items: page.docs)
        let groups = snapshot.winningGroups
        XCTAssertEqual(groups.flatMap(\.items).count, 9)
        XCTAssertTrue(groups.flatMap(\.items).allSatisfy { $0.winning == true })
        XCTAssertFalse(groups.contains { $0.id == "golden_globes" })
        XCTAssertEqual(groups.first { $0.id == "oscar" }?.items.count, 1)
        snapshot.items.removeAll { $0.winning == true }
        snapshot.items[0].winning = nil
        XCTAssertTrue(snapshot.winningGroups.isEmpty)
    }

    func testDuplicatesAndRecordsForOtherFilmsDoNotInflateCounts() throws {
        let page = try JSONDecoder().decode(MovieAwardsPage.self, from: data("movie-awards-fixture"))
        let record = try XCTUnwrap(page.docs.first)
        var foreign = record; foreign.recordID = "other"; foreign.movieID = 999
        let snapshot = MovieAwardsSnapshot(movieID: 258687, items: [record, record, foreign])
        XCTAssertEqual(snapshot.groups.flatMap(\.items).count, 1)
        XCTAssertEqual(snapshot.wins + snapshot.nominations, 1)
    }
    func testNewMetadataAndAwardsRoundTripWithoutChangingPersonalData() throws {
        var movie = try JSONDecoder().decode(Movie.self, from: data("movie-information-fixture"))
        let page = try JSONDecoder().decode(MovieAwardsPage.self, from: data("movie-awards-fixture"))
        movie.awardsSnapshot = MovieAwardsSnapshot(movieID: movie.id, items: page.docs)
        var entry = LibraryEntry(movie: movie, status: .watched)
        entry.simpleRating = 11; entry.notes = "Сохранить мою заметку"
        let repository = LibraryRepository(fileURL: URL(fileURLWithPath: "/unused"))
        let restored = try repository.decode(repository.encode(LibraryDocument(entries: [entry])))
        XCTAssertEqual(restored.entries.first?.movie.awardsSnapshot?.wins, 9)
        XCTAssertEqual(restored.entries.first?.movie.budget, movie.budget)
        XCTAssertEqual(restored.entries.first?.movie.persons?.first?.photo, movie.persons?.first?.photo)
        XCTAssertEqual(restored.entries.first?.notes, entry.notes)
        XCTAssertEqual(restored.entries.first?.effectiveRating, 11)
        XCTAssertEqual(restored.averageWatchedRating, 10)
        let legacy = try JSONDecoder().decode(Movie.self, from: Data(#"{"id":1,"name":"Старый фильм"}"#.utf8))
        XCTAssertNil(legacy.awardsSnapshot); XCTAssertNil(legacy.awards); XCTAssertNil(legacy.budget)
    }
    func testAwardsPaginationAndDiskCacheAvoidRepeatedNetworkRequests() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [AwardsProtocol.self]; config.urlCache = nil
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let records = try JSONSerialization.jsonObject(with: data("movie-awards-fixture")) as! [String: Any]
        let docs = records["docs"] as! [[String: Any]]
        let cursor = "next+/="
        let first = try JSONSerialization.data(withJSONObject: ["docs": Array(docs.prefix(2)), "hasNext": true, "next": cursor])
        let second = try JSONSerialization.data(withJSONObject: ["docs": Array(docs.prefix(3)), "hasNext": false])
        AwardsProtocol.reset(responses: [first, second])
        let api = MovieAPI(session: session, awardsDirectory: directory)
        let page = try await api.awards(movieID: 258687, key: "test", europe: false)
        XCTAssertTrue(page.hasNext)
        let complete = try await api.moreAwards(page, key: "test", europe: false)
        XCTAssertFalse(complete.hasNext); XCTAssertEqual(complete.items.count, 3)
        XCTAssertEqual(AwardsProtocol.requestCount, 2)
        let queries = AwardsProtocol.urls.compactMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        XCTAssertTrue(queries.allSatisfy { $0.path == "/v1.5/movie/awards" && $0.queryItems?.contains(URLQueryItem(name: "movieId", value: "258687")) == true })
        XCTAssertTrue(queries.last?.queryItems?.contains(URLQueryItem(name: "next", value: cursor)) ?? false)
        AwardsProtocol.status = 503
        let relaunched = MovieAPI(session: session, awardsDirectory: directory)
        let offline = try await relaunched.awards(movieID: 258687, key: "test", europe: false)
        XCTAssertEqual(offline.items, complete.items)
        XCTAssertEqual(AwardsProtocol.requestCount, 2)
        do { _ = try await relaunched.awards(movieID: 258687, force: true, key: "test", europe: false); XCTFail("Expected server failure") } catch {}
        let retained = await relaunched.cachedAwards(movieID: 258687)
        XCTAssertEqual(retained?.items, complete.items)
    }
    func testExpiredAwardsRefreshAndForbiddenMeansQuotaLimit() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let stale = MovieAwardsSnapshot(movieID: 258687, items: [], fetchedAt: Date(timeIntervalSinceNow: -8 * 86_400))
        try encoder.encode(stale).write(to: directory.appendingPathComponent("258687.json"))
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [AwardsProtocol.self]; config.urlCache = nil
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        AwardsProtocol.reset(responses: [try data("movie-awards-fixture")])
        let api = MovieAPI(session: session, awardsDirectory: directory)
        let fresh = try await api.awards(movieID: 258687, key: "test", europe: false)
        XCTAssertEqual(fresh.items.count, 22); XCTAssertEqual(AwardsProtocol.requestCount, 1)
        AwardsProtocol.status = 403
        do { _ = try await api.awards(movieID: 258687, force: true, key: "test", europe: false); XCTFail("Expected quota failure") }
        catch { XCTAssertTrue(error.localizedDescription.contains("Лимит")) }
    }
}

private final class AwardsProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var responses: [Data] = []
    private static var storedURLs: [URL] = []
    private static var code = 200
    static var status: Int { get { lock.lock(); defer { lock.unlock() }; return code } set { lock.lock(); code = newValue; lock.unlock() } }
    static var requestCount: Int { urls.count }
    static var urls: [URL] { lock.lock(); defer { lock.unlock() }; return storedURLs }
    static func reset(responses: [Data]) { lock.lock(); self.responses = responses; storedURLs = []; code = 200; lock.unlock() }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        let index = Self.storedURLs.count; Self.storedURLs.append(request.url!)
        let data = Self.responses.isEmpty ? Data() : Self.responses[min(index, Self.responses.count - 1)]
        let status = Self.code; Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
