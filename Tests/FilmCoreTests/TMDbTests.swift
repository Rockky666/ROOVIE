import XCTest
@testable import FilmCore

final class TMDbTests: XCTestCase {
    private func api() -> MovieAPI {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TMDbProtocol.self]
        return MovieAPI(session: URLSession(configuration: config))
    }
    func testMultiSearchAndMovieTVIDIsolation() async throws {
        let response = try await api().search("same & title", page: 2, key: "test-token")
        XCTAssertEqual(response.pages, 3)
        XCTAssertEqual(response.docs.count, 2, "People are not collection items")
        let film = response.docs[0], series = response.docs[1]
        XCTAssertNotEqual(film.id, series.id)
        XCTAssertNotEqual(film.id, 42, "Old catalog IDs have a separate namespace")
        XCTAssertEqual(film.tmdbID, 42)
        XCTAssertEqual(series.tmdbMediaType, .tv)
        XCTAssertEqual(series.mediaKind, .series)
        XCTAssertTrue(film.posterURL!.absoluteString.hasPrefix("https://image.tmdb.org/"))
    }
    func testDetailsSeasonsProvidersAndMissingRatings() async throws {
        var series = Movie(id: Movie.tmdbLocalID(42, type: .tv))
        series.tmdbID = 42; series.tmdbMediaType = .tv
        let result = try await api().details(for: series, key: String(repeating: "a", count: 32))
        XCTAssertEqual(result.seasons.map(\.count), [12, 8, 2])
        XCTAssertEqual(result.tmdbRating, 8.5)
        XCTAssertEqual(result.ageRating, 18)
        XCTAssertNil(result.rating, "TMDb score cannot be labelled IMDb or KP")
        XCTAssertEqual(result.imdbID, "tt12345")
        XCTAssertTrue(result.watchPlatforms.isEmpty)
        XCTAssertNil(result.watchability, "Platforms are supplied by PoiskKino")
        XCTAssertEqual(result.persons?.first?.displayName, "Actor")
    }
    func testLegacyResolutionPreservesLibraryAndMarathonIDs() async throws {
        let legacy = Movie(id: 258687, name: "Exact", year: 2014)
        let updated = try await api().details(for: legacy, key: "test-token")
        XCTAssertEqual(updated.id, legacy.id)
        XCTAssertEqual(updated.tmdbID, 42)
        var entry = LibraryEntry(movie: updated, status: .watched)
        entry.simpleRating = 11; entry.notes = "Моя заметка"
        entry.episodeProgress = EpisodeProgress(season: 2, episode: 3)
        let repo = LibraryRepository(fileURL: URL(fileURLWithPath: "/unused"))
        let restored = try repo.decode(repo.encode(LibraryDocument(entries: [entry])))
        XCTAssertEqual(restored.entries[0].movie.tmdbID, 42)
        XCTAssertEqual(restored.entries[0].episodeProgress, entry.episodeProgress)
        XCTAssertEqual(restored.entries[0].notes, entry.notes)
        XCTAssertEqual(restored.averageWatchedRating, 10)
        XCTAssertEqual(MarathonPlan(movieIDs: [258687], library: restored.entries).entries.count, 1)
    }
    func testAmbiguousLegacyNeverUsesOldIDAsTMDbID() async throws {
        do {
            _ = try await api().details(for: Movie(id: 258687, name: "No match", year: 2000), key: "test-token")
            XCTFail("Should refuse an uncertain match")
        } catch APIError.ambiguousMatch {}
    }
    func testAuthenticationAndQuotaFailuresAreDistinct() async throws {
        for (code, expected) in [(401, "не принят"), (403, "не принят"), (429, "Лимит"), (503, "503")] {
            do { _ = try await api().search("x", key: "status-\(code)"); XCTFail("Expected \(code)") }
            catch { XCTAssertTrue(error.localizedDescription.contains(expected)) }
        }
    }
    func testLiveTMDbSearchMovieSeriesAndDiscovery() async throws {
        guard let token = ProcessInfo.processInfo.environment["TMDB_TEST_TOKEN"] else { throw XCTSkip("Live TMDb credential not provided") }
        let client = MovieAPI()
        let search = try await client.search("Интерстеллар", key: token)
        let movie = try XCTUnwrap(search.docs.first { $0.tmdbID == 157336 && $0.tmdbMediaType == .movie })
        let detail = try await client.details(for: movie, key: token)
        XCTAssertEqual(detail.year, 2014)
        XCTAssertFalse(detail.persons?.isEmpty ?? true)
        XCTAssertNotNil(detail.tmdbRating)
        let tvSearch = try await client.search("Breaking Bad", key: token)
        let tv = try XCTUnwrap(tvSearch.docs.first { $0.tmdbID == 1396 && $0.tmdbMediaType == .tv })
        let tvDetails = try await client.details(for: tv, key: token)
        XCTAssertEqual(tvDetails.seasons.filter { $0.id > 0 }.count, 5)
        let popular = try await client.discover(key: token)
        XCTAssertFalse(popular.docs.isEmpty)
        XCTAssertTrue(popular.docs.allSatisfy { $0.tmdbMediaType == .movie })
        let legacy = try await client.details(for: Movie(id: 258687, name: "Интерстеллар", year: 2014), key: token)
        XCTAssertEqual(legacy.id, 258687); XCTAssertEqual(legacy.tmdbID, 157336)
    }
}
private final class TMDbProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        XCTAssertEqual(url.host, "api.themoviedb.org")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-API-KEY"))
        if let value = request.value(forHTTPHeaderField: "Authorization"), value.hasPrefix("Bearer status-"),
           let code = Int(value.replacingOccurrences(of: "Bearer status-", with: "")) {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("{}".utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertTrue(query.contains(.init(name: "language", value: "ru-RU")))
        if query.contains(.init(name: "api_key", value: String(repeating: "a", count: 32))) {
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        } else { XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token") }
        let body: String
        if url.path == "/3/search/multi" {
            body = #"{"results":[{"id":42,"media_type":"movie","title":"Exact","release_date":"2014-01-01","poster_path":"/poster.jpg"},{"id":42,"media_type":"tv","name":"Show","first_air_date":"2014-01-01"},{"id":42,"media_type":"person","name":"Person"}],"total_pages":3,"total_results":3}"#
        } else {
            XCTAssertTrue(["/3/tv/42", "/3/movie/42"].contains(url.path))
            XCTAssertFalse(query.first { $0.name == "append_to_response" }?.value?.contains("watch/providers") ?? false)
            body = #"{"id":42,"name":"Show","title":"Exact","first_air_date":"2014-01-01","vote_average":8.5,"content_ratings":{"results":[{"iso_3166_1":"RU","rating":"18+"}]},"seasons":[{"season_number":0,"episode_count":2},{"season_number":1,"episode_count":12},{"season_number":2,"episode_count":8}],"external_ids":{"imdb_id":"tt12345"},"credits":{"cast":[{"id":1,"name":"Actor"}]},"watch/providers":{"results":{"RU":{"link":"https://www.themoviedb.org/tv/42/watch?locale=RU","flatrate":[{"provider_name":"A","logo_path":"/a.jpg"},{"provider_name":"B"}],"buy":[{"provider_name":"A"}]}}}}"#
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
