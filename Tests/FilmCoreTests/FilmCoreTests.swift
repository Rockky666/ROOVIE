import XCTest
@testable import FilmCore

final class FilmCoreTests: XCTestCase {
    func testExtraRatingShowsElevenAndCountsAsTenInCollectionStatistics() throws {
        var extra = LibraryEntry(movie: Movie(id: 1), status: .watched)
        extra.simpleRating = 11
        XCTAssertTrue(extra.isExtraRating)
        XCTAssertEqual(extra.effectiveRating, 11)
        XCTAssertEqual(extra.statisticalRating, 10)
        var eight = LibraryEntry(movie: Movie(id: 2), status: .watched)
        eight.simpleRating = 8
        var planned = LibraryEntry(movie: Movie(id: 3), status: .watchlist)
        planned.simpleRating = 11
        let unrated = LibraryEntry(movie: Movie(id: 4), status: .watched)
        let document = LibraryDocument(entries: [extra, eight, planned, unrated])
        XCTAssertEqual(try document.validated().averageWatchedRating, 9)
        XCTAssertEqual(LibraryDocument(entries: [extra]).averageWatchedRating, 10)
        XCTAssertNil(LibraryDocument(entries: [planned, unrated]).averageWatchedRating)
    }
    func testExtraRatingPersistsAndImportsWithoutBeingReducedToTen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repo = LibraryRepository(fileURL: directory.appendingPathComponent("library.json"))
        var extra = LibraryEntry(movie: Movie(id: 1), status: .watched)
        extra.simpleRating = 11
        let document = LibraryDocument(entries: [extra])
        try repo.save(document)
        let restored = try repo.load()
        XCTAssertEqual(restored.entries.first?.simpleRating, 11)
        XCTAssertEqual(restored.entries.first?.effectiveRating, 11)
        XCTAssertEqual(restored.averageWatchedRating, 10)
        let imported = try repo.merging(repo.decode(repo.encode(restored)), into: LibraryDocument())
        XCTAssertEqual(imported.entries.first?.effectiveRating, 11)
        XCTAssertEqual(imported.averageWatchedRating, 10)
        var invalid = document; invalid.entries[0].simpleRating = 12
        XCTAssertThrowsError(try repo.save(invalid))
        XCTAssertEqual(try repo.load().entries.first?.simpleRating, 11)
    }
    func testExtraRatingDoesNotChangeTheTenPointCriteriaScale() throws {
        var entry = LibraryEntry(movie: Movie(id: 1), status: .watched)
        entry.simpleRating = 11
        entry.criteria = [Criterion(name: "Визуал", score: 9)]
        entry.ratingMode = .advanced
        XCTAssertFalse(entry.isExtraRating)
        XCTAssertEqual(entry.effectiveRating, 9)
        XCTAssertEqual(entry.statisticalRating, 9)
        XCTAssertNoThrow(try LibraryDocument(entries: [entry]).validated())
        entry.ratingMode = .simple
        XCTAssertTrue(entry.isExtraRating)
        XCTAssertEqual(entry.effectiveRating, 11)
        entry.simpleRating = 10
        XCTAssertFalse(entry.isExtraRating)
        XCTAssertEqual(entry.statisticalRating, 10)
        entry.simpleRating = nil
        XCTAssertNil(entry.statisticalRating)
        entry.criteria[0].score = 11
        XCTAssertThrowsError(try LibraryDocument(entries: [entry]).validated())
    }
    func testAdvancedAverageExcludesUnratedAndRecalculatesAfterRemoval() {
        var entry = LibraryEntry(movie: Movie(id: 1), status: .watched)
        entry.simpleRating = 2; entry.ratingMode = .advanced
        entry.criteria = [Criterion(name: "Визуал", score: 10), Criterion(name: "Музыка", score: 7), Criterion(name: "Сюжет")]
        XCTAssertEqual(entry.effectiveRating!, 8.5, accuracy: 0.001)
        XCTAssertEqual(entry.ratedCriteriaCount, 2)
        entry.criteria.removeFirst()
        XCTAssertEqual(entry.effectiveRating, 7)
        entry.criteria[0].score = nil
        XCTAssertNil(entry.effectiveRating)
    }
    func testSwitchingModesPreservesIndependentRating() {
        var entry = LibraryEntry(movie: Movie(id: 1), status: .watched)
        entry.simpleRating = 6; entry.criteria = [Criterion(name: "Музыка", score: 9)]
        XCTAssertEqual(entry.effectiveRating, 6)
        entry.ratingMode = .advanced
        XCTAssertEqual(entry.effectiveRating, 9)
        entry.ratingMode = .simple
        XCTAssertEqual(entry.effectiveRating, 6)
    }
    func testAtomicPersistenceRoundTripWithCriteriaNotesAndStatus() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repo = LibraryRepository(fileURL: directory.appendingPathComponent("nested/library.json"))
        XCTAssertEqual(try repo.load().entries.count, 0)
        var entry = LibraryEntry(movie: Movie(id: 258687, name: "Интерстеллар", year: 2014), status: .watchlist)
        entry.notes = "Пересмотреть в оригинале"; entry.ratingMode = .advanced
        entry.criteria = [Criterion(name: "Атмосфера", score: 10)]
        entry.addedAt = Date(timeIntervalSince1970: 100); entry.updatedAt = entry.addedAt
        let doc = LibraryDocument(entries: [entry], defaultCriteria: ["Атмосфера"])
        try repo.save(doc)
        XCTAssertEqual(try repo.load(), doc)
        var bad = doc; bad.entries[0].simpleRating = 0
        XCTAssertThrowsError(try repo.save(bad))
        XCTAssertEqual(try repo.load(), doc, "Invalid writes must not damage the saved collection")
    }
    func testInvalidImportRejectsDuplicateIDsScoresAndCriteria() throws {
        let entry = LibraryEntry(movie: Movie(id: 1), status: .watched)
        XCTAssertThrowsError(try LibraryDocument(entries: [entry, entry]).validated())
        var bad = entry; bad.criteria[0].score = 11
        XCTAssertThrowsError(try LibraryDocument(entries: [bad]).validated())
        XCTAssertThrowsError(try LibraryDocument(defaultCriteria: ["Музыка", "музыка"]).validated())
        XCTAssertThrowsError(try LibraryDocument(defaultCriteria: ["  "]).validated())
        var future = LibraryDocument(); future.version = 99
        XCTAssertThrowsError(try future.validated())
    }
    func testImportKeepsLatestRecordAndAddsNewMovies() throws {
        let repo = LibraryRepository(fileURL: URL(fileURLWithPath: "/unused"))
        var recent = LibraryEntry(movie: Movie(id: 1), status: .watched)
        recent.updatedAt = Date(timeIntervalSince1970: 200); recent.simpleRating = 9
        var old = recent; old.updatedAt = Date(timeIntervalSince1970: 100); old.simpleRating = 3
        let newMovie = LibraryEntry(movie: Movie(id: 2), status: .watchlist)
        let merged = try repo.merging(LibraryDocument(entries: [old, newMovie]), into: LibraryDocument(entries: [recent], defaultCriteria: ["Мой критерий"]))
        XCTAssertEqual(merged.entries.count, 2)
        XCTAssertEqual(merged.entries.first { $0.id == 1 }?.simpleRating, 9)
        XCTAssertEqual(merged.defaultCriteria, ["Мой критерий"])
    }
    func testRealSearchResponseDecodes() throws {
        let url = Bundle.module.url(forResource: "search-fixture", withExtension: "json")!
        let response = try JSONDecoder().decode(SearchResponse.self, from: Data(contentsOf: url))
        let movie = try XCTUnwrap(response.docs.first)
        XCTAssertEqual(movie.id, 258687)
        XCTAssertEqual(movie.title, "Интерстеллар")
        XCTAssertNotNil(movie.posterURL)
        XCTAssertEqual(movie.year, 2014)
    }
    func testMissingKeyHasActionableError() async {
        do { _ = try await MovieAPI().search("Фильм", key: " ", europe: false); XCTFail("Expected missing key") }
        catch { XCTAssertTrue(error.localizedDescription.contains("API-ключ")) }
    }
    func testLiveSearchAndDetails() async throws {
        guard let key = ProcessInfo.processInfo.environment["KADR_TEST_API_KEY"], !key.isEmpty else { throw XCTSkip("Set KADR_TEST_API_KEY for the live API check") }
        let api = MovieAPI()
        let response = try await api.search("Интерстеллар", key: key, europe: false)
        let movie = try XCTUnwrap(response.docs.first { $0.id == 258687 })
        XCTAssertEqual(movie.year, 2014)
        let detail = try await api.movie(id: movie.id, key: key, europe: false)
        XCTAssertEqual(detail.id, movie.id)
        XCTAssertFalse(detail.persons?.isEmpty ?? true)
        let discover = try await api.discover(key: key, europe: false)
        XCTAssertFalse(discover.docs.isEmpty)
        XCTAssertTrue(discover.docs.allSatisfy { $0.isSeries != true })
    }
}
