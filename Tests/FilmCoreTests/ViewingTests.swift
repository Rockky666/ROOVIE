import XCTest
@testable import FilmCore

final class ViewingTests: XCTestCase {
    func testSearchTitleIsOneFormParameter() throws {
        let title = "1+1 & Мир? #2/100% &do=other"
        let url = Movie(id: 1, name: title).kinoPubSearchURL
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.scheme, "https")
        XCTAssertEqual(parts.host, "kinopub.my")
        XCTAssertEqual(parts.path, "/index.php")
        XCTAssertNil(parts.fragment)
        XCTAssertFalse(url.absoluteString.contains("+"))
        XCTAssertEqual(parts.queryItems, [
            .init(name: "do", value: "search"), .init(name: "subaction", value: "search"),
            .init(name: "search_start", value: "0"), .init(name: "full_search", value: "0"),
            .init(name: "story", value: title)
        ])
    }

    func testSeasonMetadataAndSpecials() throws {
        let json = #"{"id":1,"type":"anime","seasonsInfo":[{"number":0,"episodesCount":2},{"number":2},{"number":1,"episodesCount":12},{"number":1},{"number":null},{"number":-1}]}"#
        let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
        XCTAssertTrue(movie.supportsEpisodes)
        XCTAssertEqual(movie.seasons.map(\.id), [1, 2, 0])
        XCTAssertEqual(movie.seasons.map(\.count), [12, nil, 2])
        var item = Movie(id: 2)
        XCTAssertFalse(item.supportsEpisodes)
        for type in ["anime", "tv-series", "animated-series"] {
            item.type = type
            XCTAssertTrue(item.supportsEpisodes)
        }
    }

    func testLegacyLibraryProgressAndBackupMerge() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let repo = LibraryRepository(fileURL: folder.appendingPathComponent("library.json"))
        var entry = LibraryEntry(movie: Movie(id: 1), status: .watchlist)
        entry.notes = "Продолжить"
        let legacy = try repo.decode(repo.encode(LibraryDocument(entries: [entry])))
        XCTAssertNil(legacy.entries.first?.episodeProgress)
        entry.updatedAt.addTimeInterval(30)
        entry.episodeProgress = EpisodeProgress(season: 2, episode: 7)
        entry.movie.seasonsInfo = [.init(number: 2, episodesCount: 10)]
        try repo.save(LibraryDocument(entries: [entry]))
        let current = try repo.load()
        let merged = try repo.merging(legacy, into: current)
        XCTAssertEqual(merged.entries.first?.episodeProgress, entry.episodeProgress)
        XCTAssertEqual(merged.entries.first?.movie.seasons.first?.count, 10)
        XCTAssertEqual(merged.entries.first?.status, .watchlist)
        XCTAssertEqual(merged.entries.first?.notes, entry.notes)
        entry.episodeProgress = EpisodeProgress(season: 0, episode: 1)
        XCTAssertNoThrow(try repo.save(LibraryDocument(entries: [entry])))
        for invalid in [EpisodeProgress(season: -1, episode: 3), EpisodeProgress(season: 1, episode: 0)] {
            entry.episodeProgress = invalid
            XCTAssertThrowsError(try repo.save(LibraryDocument(entries: [entry])))
        }
        entry.episodeProgress = nil
        try repo.save(LibraryDocument(entries: [entry]))
        XCTAssertNil(try repo.load().entries.first?.episodeProgress)
    }

    func testSeasonCursorAndEpisodeFallback() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SeasonProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let api = MovieAPI(session: session)
        let result = try await api.seasons(movieID: 42, key: "test", europe: false)
        XCTAssertEqual(result, [.init(number: 1, episodesCount: 2), .init(number: 2, episodesCount: 6)])
        do {
            _ = try await api.seasons(movieID: 43, key: "test", europe: false)
            XCTFail("Repeated cursor must terminate")
        } catch APIError.malformed {}
    }
}

private final class SeasonProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        let id = query.first { $0.name == "movieId" }?.value
        XCTAssertEqual(url.path, "/v1.5/season")
        let page: String
        if id == "42" && query.contains(.init(name: "next", value: "next=/")) {
            page = #"{"docs":[{"movieId":42,"number":2,"episodesCount":6},{"movieId":42,"number":1}],"hasNext":false}"#
        } else {
            page = #"{"docs":[{"movieId":99,"number":7},{"movieId":42,"number":1,"episodes":[{"number":1},{"number":2},{"number":2}]}],"hasNext":true,"next":"next=/"}"#
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(page.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
