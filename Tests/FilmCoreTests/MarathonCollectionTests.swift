import XCTest
@testable import FilmCore

final class MarathonCollectionTests: XCTestCase {
    func testBundledCatalogContainsAllSeventeenFranchisesAndValidUniqueFilms() throws {
        let catalog = try MarathonCatalog.load()
        XCTAssertEqual(catalog.count, 17)
        XCTAssertEqual(Set(catalog.map(\.id)).count, 17)
        XCTAssertNoThrow(try MarathonDocument(marathons: catalog).validated())
        XCTAssertTrue(catalog.allSatisfy { !$0.sources.isEmpty && $0.movies.allSatisfy { $0.year != nil && $0.posterURL != nil } })
    }
    func testPrequelsAndSpinOffsHaveNarrativeOrderAndTimelinesStaySeparated() throws {
        let catalog = try MarathonCatalog.load()
        func years(_ id: String) throws -> [Int] { try XCTUnwrap(catalog.first { $0.id == id }).movies.compactMap(\.year) }
        XCTAssertEqual(try years("hunger-games"), [2023, 2026, 2012, 2013, 2014, 2015])
        XCTAssertEqual(try years("kingsman"), [2021, 2015, 2017])
        XCTAssertEqual(try years("fast-furious"), [2001, 2003, 2009, 2011, 2013, 2006, 2015, 2017, 2019, 2021, 2023])
        XCTAssertEqual(try years("john-wick"), [2014, 2017, 2019, 2025, 2023])
        let marvelIDs = try XCTUnwrap(catalog.first { $0.id == "marvel" }).movies.map(\.id)
        XCTAssertLessThan(try XCTUnwrap(marvelIDs.firstIndex(of: 1008445)), try XCTUnwrap(marvelIDs.firstIndex(of: 1198811)))
        for id in ["terminator", "x-men", "transformers"] {
            let value = try XCTUnwrap(catalog.first { $0.id == id })
            XCTAssertGreaterThan(value.groups.count, 2)
            XCTAssertTrue(value.groups.dropFirst().contains { $0.note != nil })
        }
    }
    func testCustomMarathonsRoundTripWithOrderAndProgressFromLibrary() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let repo = MarathonRepository(fileURL: folder.appendingPathComponent("marathons.json"))
        XCTAssertTrue(try repo.load().marathons.isEmpty)
        var movie = Movie(id: 5, name: "Первый", year: 2005); movie.movieLength = 100
        let second = Movie(id: 8, name: "Второй", year: 1999)
        let value = MovieMarathon(name: "Моя история", groups: [MarathonGroup(title: "Порядок", movies: [movie, second])])
        try repo.save(MarathonDocument(marathons: [value]))
        let restored = try XCTUnwrap(repo.load().marathons.first)
        XCTAssertEqual(restored, value)
        XCTAssertEqual(restored.movies.map(\.id), [5, 8])
        XCTAssertEqual(restored.watchedCount(in: [LibraryEntry(movie: second, status: .watched), LibraryEntry(movie: movie, status: .watchlist)]), 1)
        XCTAssertEqual(restored.durationText, "1 ч 40 мин")
        XCTAssertEqual(restored.unknownDurationCount, 1)
        XCTAssertEqual(restored.durationLabel, "от 1 ч 40 мин")
        let copy = restored.editableCopy()
        XCTAssertNotEqual(copy.id, restored.id)
        XCTAssertEqual(copy.movies, restored.movies)
        var invalid = value; invalid.groups[0].movies.append(movie)
        XCTAssertThrowsError(try repo.save(MarathonDocument(marathons: [invalid])))
        XCTAssertEqual(try repo.load().marathons.first, value)
    }
    func testCorruptAndInvalidFilesAreNeverOverwrittenByLoad() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let repo = MarathonRepository(fileURL: folder.appendingPathComponent("marathons.json"))
        let original = Data("not json".utf8); try original.write(to: repo.fileURL)
        XCTAssertThrowsError(try repo.load())
        XCTAssertEqual(try Data(contentsOf: repo.fileURL), original)
        XCTAssertThrowsError(try MarathonDocument(marathons: [MovieMarathon(name: " ", groups: [])]).validated())
    }
}
