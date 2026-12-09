import XCTest
@testable import FilmCore

final class MarathonPlanTests: XCTestCase {
    func testPlanPreservesOrderAndSkipsDuplicatesAndDeletedMovies() {
        let library = (1...3).map { LibraryEntry(movie: Movie(id: $0), status: .watchlist) }
        let plan = MarathonPlan(movieIDs: [3, 99, 1, 3, 2, 1], library: library)
        XCTAssertEqual(plan.entries.map(\.id), [3, 1, 2])
    }
    func testDurationCountsKnownMinutesAndReportsMissingDurations() {
        let library = [120, 95, 0, -1, nil].enumerated().map { index, minutes in
            var movie = Movie(id: index); movie.movieLength = minutes
            return LibraryEntry(movie: movie, status: .watchlist)
        }
        let plan = MarathonPlan(movieIDs: library.map(\.id), library: library)
        XCTAssertEqual(plan.totalMinutes, 215)
        XCTAssertEqual(plan.unknownDurationCount, 3)
        XCTAssertEqual(plan.durationText, "3 ч 35 мин")
    }
    func testDurationFormatsEmptyMinutesAndWholeHours() {
        XCTAssertEqual(MarathonPlan(movieIDs: [], library: []).durationText, "—")
        for (minutes, expected) in [(45, "45 мин"), (120, "2 ч")] {
            var movie = Movie(id: 1); movie.movieLength = minutes
            let entry = LibraryEntry(movie: movie, status: .watched)
            XCTAssertEqual(MarathonPlan(movieIDs: [1], library: [entry]).durationText, expected)
        }
    }
}
