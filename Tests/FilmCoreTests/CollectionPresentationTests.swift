import XCTest
@testable import FilmCore

final class CollectionPresentationTests: XCTestCase {
    func testAnimationSeriesStayInSeriesExceptAnime() throws {
        for json in [
            #"{"id":1,"type":"animated-series","isSeries":false,"genres":[{"name":"мультфильм"}]}"#,
            #"{"id":4,"type":"tv-series"}"#,
            #"{"id":5,"typeNumber":2}"#
        ] {
            let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
            XCTAssertEqual(movie.mediaKind, .series)
            XCTAssertTrue(MediaFilter.series.includes(movie))
            XCTAssertFalse(MediaFilter.cartoon.includes(movie))
            XCTAssertFalse(MediaFilter.anime.includes(movie))
        }
    }
    func testAnimeSeriesUseAnimeFilterAndKeepEpisodeTracking() throws {
        for json in [
            #"{"id":2,"type":"anime","isSeries":true,"genres":[{"name":"аниме"}]}"#,
            #"{"id":3,"typeNumber":5,"genres":[{"name":"аниме"}]}"#,
            #"{"id":4,"tmdbMediaType":"tv","type":"tv-series","genres":[{"name":"Аниме"}]}"#
        ] {
            let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
            XCTAssertEqual(movie.mediaKind, .anime)
            XCTAssertTrue(MediaFilter.anime.includes(movie))
            XCTAssertFalse(MediaFilter.series.includes(movie))
            XCTAssertTrue(movie.supportsEpisodes)
            XCTAssertTrue(movie.isEpisodic)
            var feature = movie; feature.isSeries = false; feature.type = "anime"
            feature.typeNumber = 4; feature.tmdbMediaType = .movie
            feature.year = 2020
            var series = movie; series.year = 2020
            feature.name = "Same name"; series.name = feature.name
            XCTAssertFalse(feature.matchesLegacy(series), "Matching must distinguish anime films and anime series")
        }
    }
    func testFeatureAnimationAndLegacyMoviesClassifyWithoutNewMetadata() throws {
        for (json, expected) in [
            (#"{"id":1,"type":"anime","isSeries":false}"#, MediaFilter.anime),
            (#"{"id":2,"type":"cartoon"}"#, .cartoon),
            (#"{"id":3,"genres":[{"name":"Мультфильм"},{"name":"Аниме"}]}"#, .anime),
            (#"{"id":4,"genres":[{"name":"мультфильм"}]}"#, .cartoon),
            (#"{"id":5}"#, .movie),
            (#"{"id":6,"typeNumber":4}"#, .anime),
            (#"{"id":7,"typeNumber":3}"#, .cartoon)
        ] {
            let movie = try JSONDecoder().decode(Movie.self, from: Data(json.utf8))
            XCTAssertEqual(movie.mediaKind, expected)
            XCTAssertTrue(MediaFilter.all.includes(movie))
            XCTAssertEqual(MediaFilter.allCases.filter { $0 != .all && $0.includes(movie) }.count, 1)
        }
    }
    func testTypeMetadataSurvivesSavingAndReadingOlderCollection() throws {
        let repo = LibraryRepository(fileURL: URL(fileURLWithPath: "/unused"))
        var movie = Movie(id: 1); movie.type = "animated-series"; movie.typeNumber = 5; movie.isSeries = true
        let document = LibraryDocument(entries: [LibraryEntry(movie: movie, status: .watched)])
        let restored = try repo.decode(repo.encode(document))
        XCTAssertEqual(restored.entries[0].movie.type, "animated-series")
        XCTAssertEqual(restored.entries[0].movie.typeNumber, 5)
        XCTAssertEqual(restored.entries[0].movie.mediaKind, .series)
    }
    func testMarathonAverageUsesOnlyPersonallyRatedWatchedPartsAndCapsEleven() {
        let movies = (1...4).map { Movie(id: $0) }
        let marathon = MovieMarathon(name: "Тест", groups: [MarathonGroup(title: "Порядок", movies: movies)])
        var extra = LibraryEntry(movie: movies[0], status: .watched); extra.simpleRating = 11
        var advanced = LibraryEntry(movie: movies[1], status: .watched); advanced.ratingMode = .advanced
        advanced.criteria = [Criterion(name: "Сюжет", score: 7), Criterion(name: "Музыка", score: 9)]
        let unrated = LibraryEntry(movie: movies[2], status: .watched)
        var later = LibraryEntry(movie: movies[3], status: .watchlist); later.simpleRating = 1
        var outside = LibraryEntry(movie: Movie(id: 99), status: .watched); outside.simpleRating = 1
        XCTAssertEqual(marathon.averageRating(in: [extra, advanced, unrated, later, outside]), 9)
        XCTAssertNil(marathon.averageRating(in: [unrated, later, outside]))
        XCTAssertNil(marathon.averageRating(in: []))
    }
    func testCoverSizeKeepsFiniteValuesAndSupportedLimits() {
        XCTAssertEqual(PosterSizing.clamped(145), 145)
        XCTAssertEqual(PosterSizing.clamped(-30), 110)
        XCTAssertEqual(PosterSizing.clamped(999), 260)
        XCTAssertEqual(PosterSizing.clamped(.nan), PosterSizing.standard)
        XCTAssertEqual(PosterSizing.clamped(.infinity), PosterSizing.standard)
    }
}
