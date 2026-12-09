import Foundation

public enum MediaFilter: String, CaseIterable, Sendable {
    case all, movie, series, cartoon, anime
    public var title: String {
        switch self {
        case .all: return "Все"
        case .movie: return "Фильмы"
        case .series: return "Сериалы"
        case .cartoon: return "Мультфильмы"
        case .anime: return "Аниме"
        }
    }
    public var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .movie: return "film"
        case .series: return "tv"
        case .cartoon: return "sparkles"
        case .anime: return "sun.max"
        }
    }
    public func includes(_ movie: Movie) -> Bool { self == .all || movie.mediaKind == self }
}

extension Movie {
    public var mediaKind: MediaFilter {
        let value = type?.lowercased()
        if isSeries == true || ["tv-series", "animated-series", "tv-show"].contains(value ?? "") || [2, 5, 6].contains(typeNumber ?? 0) { return .series }
        let names = Set((genres ?? []).map { $0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        if value == "anime" || typeNumber == 4 || names.contains("аниме") { return .anime }
        if value == "cartoon" || typeNumber == 3 || names.contains("мультфильм") { return .cartoon }
        return .movie
    }
}

public enum PosterSizing {
    public static let range: ClosedRange<Double> = 110...260
    public static let standard: Double = 145
    public static func clamped(_ value: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : standard
    }
}
