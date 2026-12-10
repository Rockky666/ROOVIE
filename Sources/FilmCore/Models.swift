import Foundation

public struct Movie: Codable, Identifiable, Equatable, Sendable {
    public var id: Int
    public var poiskkinoID: Int?
    public var poiskkinoUpdatedAt: Date?
    public var tmdbID: Int?
    public var tmdbMediaType: TMDbMediaType?
    public var tmdbRating: Double?
    public var tmdbVotes: Int?
    public var imdbID: String?
    public var name: String?
    public var alternativeName: String?
    public var year: Int?
    public var description: String?
    public var shortDescription: String?
    public var movieLength: Int?
    public var ageRating: Int?
    public var poster: ImageLinks?
    public var backdrop: ImageLinks?
    public var rating: PublicRating?
    public var genres: [NamedValue]?
    public var countries: [NamedValue]?
    public var persons: [Person]?
    public var seasonsInfo: [SeasonInfo]?
    public var isSeries: Bool?
    public var type: String?
    public var typeNumber: Int?
    public var watchability: Watchability?
    public var slogan: String?
    public var ratingMpaa: String?
    public var budget: MoneyValue?
    public var fees: MovieFees?
    public var premiere: MoviePremiere?
    public var videos: MovieVideos?
    public var votes: MovieVotes?
    public var top250: Int?
    public var awards: [MovieAward]?
    public var awardsSnapshot: MovieAwardsSnapshot?

    public init(id: Int, name: String? = nil, year: Int? = nil) {
        self.id = id; self.name = name; self.year = year
    }
    public var title: String { [name, alternativeName].compactMap { $0 }.first { !$0.isEmpty } ?? "Без названия" }
    public var posterURL: URL? { URL(string: poster?.url ?? poster?.previewUrl ?? "") }
    public var thumbnailURL: URL? { URL(string: poster?.previewUrl ?? poster?.url ?? "") }
    public var summary: String { [description, shortDescription].compactMap { $0 }.first { !$0.isEmpty } ?? "У этого фильма пока нет описания." }
    public var watchPlatforms: [WatchPlatform] { watchability?.platforms ?? [] }
    public var metadata: String {
        [year.map(String.init), genres?.prefix(2).map(\.name).joined(separator: ", "),
         movieLength.flatMap { $0 > 0 ? "\($0) мин" : nil }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
}
public struct ImageLinks: Codable, Equatable, Sendable { public var url: String?; public var previewUrl: String? }
public struct PublicRating: Codable, Equatable, Sendable { public var kp: Double?; public var imdb: Double? }
public struct NamedValue: Codable, Equatable, Sendable { public var name: String }
public struct Person: Codable, Equatable, Sendable {
    public var id: Int?
    public var name: String?
    public var enName: String?
    public var enProfession: String?
    public var photo: String?
    public var description: String?
    public var displayName: String { [name, enName].compactMap { $0 }.first { !$0.isEmpty } ?? "Имя не указано" }
}
public struct SearchResponse: Decodable, Sendable {
    public init(docs: [Movie], total: Int?, pages: Int?) { self.docs = docs; self.total = total; self.pages = pages }
    public var docs: [Movie]
    public var total: Int?
    public var pages: Int?
}

public enum WatchStatus: String, Codable, CaseIterable, Sendable {
    case watched, watchlist
    public var title: String { self == .watched ? "Просмотрен" : "Хочу посмотреть" }
    public var icon: String { self == .watched ? "checkmark.circle.fill" : "bookmark.fill" }
}
public enum RatingMode: String, Codable, Sendable { case simple, advanced }

public struct Criterion: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var score: Int?
    public init(id: UUID = UUID(), name: String, score: Int? = nil) {
        self.id = id; self.name = name; self.score = score.map { min(10, max(1, $0)) }
    }
    public static var defaults: [Criterion] {
        ["Сюжет", "Актёрская игра", "Визуал", "Музыка", "Режиссура"].map { Criterion(name: $0) }
    }
}
public struct LibraryEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: Int { movie.id }
    public var movie: Movie
    public var status: WatchStatus
    public var episodeProgress: EpisodeProgress?
    public var simpleRating: Int?
    public var ratingMode: RatingMode
    public var criteria: [Criterion]
    public var notes: String
    public var addedAt: Date
    public var updatedAt: Date
    public var watchedAt: Date?
    public init(movie: Movie, status: WatchStatus, criteria: [Criterion] = Criterion.defaults) {
        self.movie = movie; self.status = status; self.criteria = criteria
        self.ratingMode = .simple; self.notes = ""
        self.addedAt = Date(); self.updatedAt = Date()
        self.watchedAt = status == .watched ? Date() : nil
    }
    public var effectiveRating: Double? {
        if ratingMode == .simple { return simpleRating.flatMap { (1...11).contains($0) ? Double($0) : nil } }
        let scores = criteria.compactMap(\.score).filter { (1...10).contains($0) }
        guard !scores.isEmpty else { return nil }
        return Double(scores.reduce(0, +)) / Double(scores.count)
    }
    public var isExtraRating: Bool { ratingMode == .simple && simpleRating == 11 }
    /// Keep the special 11 visible, while all collection statistics use the ten-point scale.
    public var statisticalRating: Double? { effectiveRating.map { min($0, 10) } }
    public var ratedCriteriaCount: Int { criteria.filter { $0.score.map { (1...10).contains($0) } ?? false }.count }
}

public struct LibraryDocument: Codable, Equatable, Sendable {
    public var version: Int = 1
    public var entries: [LibraryEntry]
    public var defaultCriteria: [String]
    public init(entries: [LibraryEntry] = [], defaultCriteria: [String] = Criterion.defaults.map(\.name)) {
        self.entries = entries; self.defaultCriteria = defaultCriteria
    }
    public var averageWatchedRating: Double? {
        let values = entries.filter { $0.status == .watched }.compactMap(\.statisticalRating)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
    public func validated() throws -> LibraryDocument {
        guard version == 1 else { throw LibraryError.invalidFile("Эта версия файла пока не поддерживается.") }
        guard Set(entries.map(\.id)).count == entries.count else { throw LibraryError.invalidFile("В файле есть повторяющиеся фильмы.") }
        guard defaultCriteria.count <= 30, entries.allSatisfy({ $0.criteria.count <= 30 }) else { throw LibraryError.invalidFile("В наборе может быть не больше 30 критериев.") }
        for names in [defaultCriteria] + entries.map({ $0.criteria.map(\.name) }) {
            let clean = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard clean.allSatisfy({ !$0.isEmpty && $0.count <= 60 }), Set(clean.map { $0.lowercased() }).count == clean.count else {
                throw LibraryError.invalidFile("Названия критериев должны быть уникальными, длиной от 1 до 60 символов.")
            }
        }
        guard entries.allSatisfy({ $0.episodeProgress?.isValid != false }) else {
            throw LibraryError.invalidFile("Некорректный номер сезона или серии.")
        }
        guard entries.allSatisfy({ entry in
            (entry.simpleRating.map { (1...11).contains($0) } ?? true) &&
            entry.criteria.allSatisfy { $0.score.map { (1...10).contains($0) } ?? true } &&
            Set(entry.criteria.map(\.id)).count == entry.criteria.count
        }) else { throw LibraryError.invalidFile("Общая оценка должна быть от 1 до 10 или экстра-оценкой 11. Оценки критериев — от 1 до 10; критерии не должны повторяться.") }
        return self
    }
}
public enum LibraryError: LocalizedError {
    case invalidFile(String)
    public var errorDescription: String? { switch self { case .invalidFile(let message): return message } }
}
