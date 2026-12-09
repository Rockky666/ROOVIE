import Foundation

public struct MarathonPlan: Sendable {
    public let entries: [LibraryEntry]
    public init(movieIDs: [Int], library: [LibraryEntry]) {
        let movies = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<Int>()
        entries = movieIDs.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return movies[id]
        }
    }
    public var totalMinutes: Int { entries.compactMap { $0.movie.movieLength }.filter { $0 > 0 }.reduce(0, +) }
    public var unknownDurationCount: Int { entries.filter { ($0.movie.movieLength ?? 0) <= 0 }.count }
    public var durationText: String {
        guard totalMinutes > 0 else { return "—" }
        let hours = totalMinutes / 60; let minutes = totalMinutes % 60
        if hours == 0 { return "\(minutes) мин" }
        return minutes == 0 ? "\(hours) ч" : "\(hours) ч \(minutes) мин"
    }
}
