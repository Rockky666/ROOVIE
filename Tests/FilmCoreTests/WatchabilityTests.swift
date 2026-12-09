import XCTest
@testable import FilmCore

final class WatchabilityTests: XCTestCase {
    private func fixture() throws -> Movie {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "watchability-fixture", withExtension: "json"))
        return try JSONDecoder().decode(Movie.self, from: Data(contentsOf: url))
    }
    func testRealResponseProvidesPlatformNamesAndMovieLinksWithOptionalLogos() throws {
        let movie = try fixture()
        XCTAssertEqual(movie.id, 535341)
        XCTAssertEqual(movie.watchPlatforms.map(\.displayName), ["START", "PREMIER", "Иви", "Okko", "Kinopoisk HD"])
        XCTAssertTrue(movie.watchPlatforms.allSatisfy { $0.destinationURL?.scheme == "https" })
        XCTAssertNotNil(movie.watchPlatforms.first?.logoURL)
        XCTAssertNil(movie.watchPlatforms.last?.logoURL, "The actual API can omit a platform logo")
    }
    func testMissingNullAndEmptyPlatformsKeepLegacyMoviesReadable() throws {
        for json in [#"{"id":1}"#, #"{"id":1,"watchability":null}"#,
                     #"{"id":1,"watchability":{}}"#, #"{"id":1,"watchability":{"items":null}}"#,
                     #"{"id":1,"watchability":{"items":[]}}"#] {
            let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
            XCTAssertTrue(movie.watchPlatforms.isEmpty)
        }
    }
    func testDuplicateNamesAndUnusableLinksAreOmitted() {
        let platforms = Watchability(items: [
            WatchPlatform(name: " START ", url: "https://start.ru/watch/movie"),
            WatchPlatform(name: "start", url: "https://start.ru/watch/movie?source=duplicate"),
            WatchPlatform(name: "Invalid", url: "javascript:alert(1)"),
            WatchPlatform(name: "Local", url: "file:///tmp/movie"),
            WatchPlatform(name: "Relative", url: "/watch/movie"),
            WatchPlatform(name: "Missing URL"),
            WatchPlatform(name: nil, url: "https://www.example.com/watch/movie")
        ]).platforms
        XCTAssertEqual(platforms.map(\.displayName), ["START", "example.com"])
        XCTAssertEqual(Set(platforms.map(\.id)).count, platforms.count)
    }
    func testWebLinksPreserveTheActualDestinationAndRejectEmbeddedCredentials() {
        let url = "https://start.ru/watch/1-1?utm_source=kinopoisk"
        XCTAssertEqual(WatchPlatform(url: url).destinationURL?.absoluteString, url)
        XCTAssertNil(WatchPlatform(url: "https://user:secret@example.com/watch").destinationURL)
        XCTAssertNil(WatchPlatform(url: "https:///watch").destinationURL)
        XCTAssertNil(WatchPlatform(url: "https://").destinationURL)
    }
    func testSavingAndExportingPlatformsPreservesPersonalRatingsAndNotes() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repo = LibraryRepository(fileURL: directory.appendingPathComponent("library.json"))
        var entry = LibraryEntry(movie: try fixture(), status: .watchlist)
        entry.simpleRating = 11; entry.notes = "Моя личная заметка"
        try repo.save(LibraryDocument(entries: [entry]))
        let restored = try repo.load()
        XCTAssertEqual(restored.entries.first?.movie.watchPlatforms.count, 5)
        XCTAssertEqual(restored.entries.first?.simpleRating, 11)
        XCTAssertEqual(restored.entries.first?.notes, entry.notes)
        let exported = try repo.decode(repo.encode(restored))
        XCTAssertEqual(exported.entries.first?.movie.watchability, entry.movie.watchability)
    }
}
