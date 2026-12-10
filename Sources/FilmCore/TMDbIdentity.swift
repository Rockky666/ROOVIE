import Foundation

public enum TMDbMediaType: String, Codable, Sendable { case movie, tv }

extension Movie {
    public static func tmdbLocalID(_ remoteID: Int, type: TMDbMediaType) -> Int {
        1_000_000_000_000 + remoteID * 2 + (type == .tv ? 1 : 0)
    }
    public var tmdbURL: URL? {
        guard let tmdbID, let tmdbMediaType else { return nil }
        return URL(string: "https://www.themoviedb.org/\(tmdbMediaType.rawValue)/\(tmdbID)")
    }
    public var publicScore: Double? { tmdbRating }
    public func matchesLegacy(_ other: Movie) -> Bool {
        guard tmdbID == nil || other.tmdbID == nil, let year, year == other.year,
              (mediaKind == .series) == (other.mediaKind == .series) else { return false }
        func names(_ m: Movie) -> Set<String> {
            Set([m.name, m.alternativeName].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
        }
        return !names(self).isDisjoint(with: names(other))
    }
}
