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
}
