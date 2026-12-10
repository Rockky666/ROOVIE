import Foundation

public struct AwardDefinition: Codable, Equatable, Sendable {
    public var slug: String
    public var id: Int?
    public var name: String?
    public var alternativeName: String?
    public var logo: ImageLinks?
}
public enum AwardCatalog {
    public static let definitions: [AwardDefinition] = {
        guard let url = Bundle.module.url(forResource: "AwardCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let awards = try? JSONDecoder().decode([AwardDefinition].self, from: data) else { return [] }
        return awards
    }()
    public static func definition(for event: AwardEvent?) -> AwardDefinition? {
        guard let event else { return nil }
        if let slug = event.slug, let award = definitions.first(where: { $0.slug == slug }) { return award }
        if let id = event.id, let award = definitions.first(where: { $0.id == id }) { return award }
        guard let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        return definitions.first { [$0.name, $0.alternativeName].compactMap { $0 }.contains { $0.caseInsensitiveCompare(title) == .orderedSame } }
    }
}
public struct AwardEvent: Codable, Equatable, Sendable {
    public var title: String?
    public var year: Int?
    public var slug: String?
    public var id: Int?
}
public struct AwardNomination: Codable, Equatable, Sendable {
    public var award: AwardEvent?
    public var title: String?
    public var id: Int?
}
public struct MovieAward: Codable, Equatable, Identifiable, Sendable {
    public var recordID: String?
    public var movieID: Int?
    public var nomination: AwardNomination?
    public var winning: Bool?
    enum CodingKeys: String, CodingKey { case recordID = "id", movieID = "movieId", nomination, winning }
    public var id: String {
        recordID ?? "\(movieID ?? 0)|\(groupID)|\(nomination?.award?.year ?? 0)|\(nomination?.id ?? 0)|\(nomination?.title ?? "")|\(winning.map(String.init) ?? "unknown")"
    }
    public var groupID: String {
        let event = nomination?.award
        if let definition = AwardCatalog.definition(for: event) { return definition.slug }
        if let slug = event?.slug?.trimmingCharacters(in: .whitespacesAndNewlines), !slug.isEmpty { return slug }
        if let id = event?.id, id > 0 { return "award-\(id)" }
        if let title = event?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { return title }
        return "unknown"
    }
    public var category: String {
        let text = nomination?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? "Категория не указана" : text
    }
    public var resultTitle: String { winning == true ? "Победа" : winning == false ? "Номинация" : "Участие" }
}
public struct MovieAwardsPage: Decodable, Sendable {
    public var docs: [MovieAward]
    public var next: String?
    public var hasNext: Bool
}
public struct MovieAwardsSnapshot: Codable, Equatable, Sendable {
    public var movieID: Int
    public var items: [MovieAward]
    public var fetchedAt: Date
    public var next: String?
    public var hasNext: Bool
    public var fromMovieCard: Bool
    public init(movieID: Int, items: [MovieAward], fetchedAt: Date = Date(), next: String? = nil,
                hasNext: Bool = false, fromMovieCard: Bool = false) {
        self.movieID = movieID; self.items = items; self.fetchedAt = fetchedAt
        self.next = next; self.hasNext = hasNext; self.fromMovieCard = fromMovieCard
    }
    private var validItems: [MovieAward] {
        var known = Set<String>()
        return items.filter { ($0.movieID == nil || $0.movieID == movieID) && $0.groupID != "unknown" && known.insert($0.id).inserted }
    }
    public var wins: Int { validItems.filter { $0.winning == true }.count }
    public var nominations: Int { validItems.filter { $0.winning == false }.count }
    public static func cached(movieID: Int) -> MovieAwardsSnapshot? {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ROOVIE/Awards")
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("\(movieID).json")),
              let snapshot = try? decoder.decode(Self.self, from: data), snapshot.movieID == movieID else { return nil }
        return snapshot
    }
    public var winningGroups: [MovieAwardGroup] {
        var winsOnly = self
        winsOnly.items = items.filter { $0.winning == true }
        return winsOnly.groups
    }
    public var groups: [MovieAwardGroup] {
        return Dictionary(grouping: validItems, by: \.groupID).map { key, values in
            MovieAwardGroup(id: key, items: values.sorted {
                if $0.winning != $1.winning { return ($0.winning == true ? 0 : $0.winning == false ? 1 : 2) < ($1.winning == true ? 0 : $1.winning == false ? 1 : 2) }
                if $0.nomination?.award?.year != $1.nomination?.award?.year { return ($0.nomination?.award?.year ?? 0) > ($1.nomination?.award?.year ?? 0) }
                return $0.category.localizedStandardCompare($1.category) == .orderedAscending
            })
        }.sorted {
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
}
public struct MovieAwardGroup: Identifiable, Sendable {
    public var id: String
    public var items: [MovieAward]
    public var definition: AwardDefinition? { AwardCatalog.definition(for: items.first?.nomination?.award) }
    public var title: String { definition?.name ?? items.first?.nomination?.award?.title ?? "Кинопремия" }
    public var logoURL: URL? { WatchPlatform(url: definition?.logo?.url).destinationURL }
    public var sortOrder: Int { definition?.id ?? 1_000 }
    public var wins: Int { items.filter { $0.winning == true }.count }
    public var nominations: Int { items.filter { $0.winning == false }.count }
    public var years: String { Set(items.compactMap { $0.nomination?.award?.year }).sorted(by: >).map(String.init).joined(separator: ", ") }
}
