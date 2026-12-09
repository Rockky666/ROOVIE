import Foundation

public struct MovieMarathon: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var groups: [MarathonGroup]
    public var sources: [MarathonSource]
    public init(id: String = UUID().uuidString, name: String, summary: String = "", groups: [MarathonGroup], sources: [MarathonSource] = []) {
        self.id = id; self.name = name; self.summary = summary; self.groups = groups; self.sources = sources
    }
    public var movies: [Movie] { groups.flatMap(\.movies) }
    public var durationText: String { MarathonPlan(movieIDs: movies.map(\.id), library: movies.map { LibraryEntry(movie: $0, status: .watchlist) }).durationText }
    public var unknownDurationCount: Int { movies.filter { ($0.movieLength ?? 0) <= 0 }.count }
    public var durationLabel: String { unknownDurationCount > 0 && durationText != "—" ? "от \(durationText)" : durationText }
    public func watchedCount(in library: [LibraryEntry]) -> Int {
        let watched = Set(library.filter { $0.status == .watched }.map(\.id))
        return movies.filter { watched.contains($0.id) }.count
    }
    public func averageRating(in library: [LibraryEntry]) -> Double? {
        let ids = Set(movies.map(\.id))
        let ratings = library.filter { ids.contains($0.id) && $0.status == .watched }.compactMap(\.statisticalRating)
        return ratings.isEmpty ? nil : ratings.reduce(0, +) / Double(ratings.count)
    }
    public func editableCopy() -> MovieMarathon {
        MovieMarathon(name: name, summary: summary, groups: [MarathonGroup(title: "Мой порядок просмотра", movies: movies)])
    }
}
public struct MarathonGroup: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var note: String?
    public var movies: [Movie]
    public init(id: String = UUID().uuidString, title: String, note: String? = nil, movies: [Movie]) {
        self.id = id; self.title = title; self.note = note; self.movies = movies
    }
}
public struct MarathonSource: Codable, Equatable, Sendable {
    public var title: String
    public var url: URL
}
public enum MarathonCatalog {
    public static func load() throws -> [MovieMarathon] {
        guard let url = Bundle.module.url(forResource: "MarathonCatalog", withExtension: "json") else {
            throw LibraryError.invalidFile("Не найден каталог марафонов.")
        }
        let values = try JSONDecoder().decode([MovieMarathon].self, from: Data(contentsOf: url))
        _ = try MarathonDocument(marathons: values).validated()
        return values
    }
}
public struct MarathonDocument: Codable, Equatable, Sendable {
    public var version = 1
    public var marathons: [MovieMarathon]
    public init(marathons: [MovieMarathon] = []) { self.marathons = marathons }
    public func validated() throws -> MarathonDocument {
        guard version == 1, marathons.count <= 200, Set(marathons.map(\.id)).count == marathons.count else {
            throw LibraryError.invalidFile("Файл подборок имеет неподдерживаемую версию, повторяющиеся подборки или превышает лимит 200 подборок.")
        }
        for value in marathons {
            guard !value.id.isEmpty, (1...80).contains(value.name.trimmingCharacters(in: .whitespacesAndNewlines).count), value.summary.count <= 2000,
                  !value.movies.isEmpty, value.movies.count <= 500, value.movies.allSatisfy({ $0.id > 0 }),
                  Set(value.movies.map(\.id)).count == value.movies.count,
                  Set(value.groups.map(\.id)).count == value.groups.count else {
                throw LibraryError.invalidFile("У подборки должно быть название до 80 символов и от 1 до 500 разных фильмов.")
            }
        }
        return self
    }
}
public struct MarathonRepository {
    public let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public static var standard: MarathonRepository {
        MarathonRepository(fileURL: LibraryRepository.standard.fileURL.deletingLastPathComponent().appendingPathComponent("marathons.json"))
    }
    public func load() throws -> MarathonDocument {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return MarathonDocument() }
        return try JSONDecoder().decode(MarathonDocument.self, from: Data(contentsOf: fileURL)).validated()
    }
    public func save(_ document: MarathonDocument) throws {
        _ = try document.validated()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(document)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
}
