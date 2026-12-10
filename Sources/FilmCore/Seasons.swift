import Foundation

public struct EpisodeProgress: Codable, Equatable, Sendable {
    public var season: Int
    public var episode: Int

    public init(season: Int, episode: Int) {
        self.season = season
        self.episode = episode
    }

    var isValid: Bool { season >= 0 && episode > 0 }
}

public struct SeasonInfo: Codable, Equatable, Sendable {
    public let number: Int?
    public let episodesCount: Int?

    public init(number: Int?, episodesCount: Int?) {
        self.number = number
        self.episodesCount = episodesCount
    }
}

public struct Season: Identifiable, Equatable, Sendable {
    public let id: Int
    public let count: Int?
    public var title: String { id == 0 ? "Спецвыпуски" : "Сезон \(id)" }

    public static func normalized(_ items: [SeasonInfo]) -> [Season] {
        var seasons = [Int: Season]()
        for item in items {
            guard let number = item.number, number >= 0 else { continue }
            let count = max(item.episodesCount ?? 0, seasons[number]?.count ?? 0)
            seasons[number] = Season(id: number, count: count > 0 ? count : nil)
        }
        // Keep specials selectable without making them the default season.
        return seasons.values.sorted { $0.id == 0 ? false : ($1.id == 0 || $0.id < $1.id) }
    }
}

extension Movie {
    public var isEpisodic: Bool {
        tmdbMediaType == .tv || isSeries == true ||
            ["tv-series", "animated-series", "tv-show"].contains(type?.lowercased() ?? "") ||
            [2, 5, 6].contains(typeNumber ?? 0)
    }
    public var seasons: [Season] { Season.normalized(seasonsInfo ?? []) }
    public var supportsEpisodes: Bool { isEpisodic || mediaKind == .anime || !seasons.isEmpty }
}
