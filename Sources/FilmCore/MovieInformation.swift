import Foundation

public struct MoneyValue: Codable, Equatable, Sendable {
    public var value: Double?
    public var currency: String?
    public var formatted: String? {
        guard let value, value > 0 else { return nil }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.numberStyle = .decimal; formatter.maximumFractionDigits = 0
        let number = formatter.string(from: NSNumber(value: value)) ?? String(Int(value))
        return [number, currency].compactMap { $0 }.joined(separator: " ")
    }
}
public struct MovieFees: Codable, Equatable, Sendable {
    public var world: MoneyValue?
    public var russia: MoneyValue?
    public var usa: MoneyValue?
}
public struct MoviePremiere: Codable, Equatable, Sendable {
    public var world: String?
    public var russia: String?
    public var digital: String?
    public var rerelease: String?
    public static func displayDate(_ value: String?) -> String? {
        guard let value, value.count >= 10 else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX"); parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"; parser.isLenient = false
        guard let date = parser.date(from: String(value.prefix(10))) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU"); formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "d MMMM yyyy"
        return formatter.string(from: date)
    }
}
public struct MovieVotes: Codable, Equatable, Sendable { public var kp: Int?; public var imdb: Int? }
public struct MovieVideos: Codable, Equatable, Sendable { public var trailers: [MovieTrailer]? }
public struct MovieTrailer: Codable, Equatable, Sendable {
    public var url: String?
    public var name: String?
    public var site: String?
    public var destinationURL: URL? { WatchPlatform(url: url).destinationURL }
}
