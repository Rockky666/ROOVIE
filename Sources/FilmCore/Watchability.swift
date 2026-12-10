import Foundation

/// Platform links returned in the movie's `watchability` field by PoiskKino.
public struct Watchability: Codable, Equatable, Sendable {
    public var items: [WatchPlatform]?
    public init(items: [WatchPlatform]? = nil) { self.items = items }
    public var platforms: [WatchPlatform] {
        var names = Set<String>()
        return (items ?? []).filter { platform in
            guard platform.destinationURL != nil else { return false }
            let key = platform.displayName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "ru_RU"))
            return names.insert(key).inserted
        }
    }
}

public struct WatchPlatform: Codable, Equatable, Identifiable, Sendable {
    public var name: String?
    public var url: String?
    public var logo: ImageLinks?
    public init(name: String? = nil, url: String? = nil, logo: ImageLinks? = nil) {
        self.name = name; self.url = url; self.logo = logo
    }
    public var id: String { displayName + "|" + (destinationURL?.absoluteString ?? url ?? "") }
    public var destinationURL: URL? { Self.webURL(url) }
    public var logoURL: URL? { Self.webURL(logo?.url ?? logo?.previewUrl) }
    public var displayName: String {
        let text = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !text.isEmpty { return text }
        let host = destinationURL?.host ?? "Платформа"
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
    private static func webURL(_ value: String?) -> URL? {
        guard let value, let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }
}

extension Movie {
    public var kinoPubSearchURL: URL {
        var components = URLComponents(string: "https://kinopub.my/index.php")!
        components.queryItems = [
            .init(name: "do", value: "search"), .init(name: "subaction", value: "search"),
            .init(name: "search_start", value: "0"), .init(name: "full_search", value: "0"),
            .init(name: "story", value: title)
        ]
        // PHP form decoding treats a literal plus sign as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }
}
