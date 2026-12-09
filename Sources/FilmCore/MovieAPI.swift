import Foundation

public enum APIError: LocalizedError {
    case missingKey, unauthorized, limit, server(Int), malformed
    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Добавьте API-ключ ПоискКино в настройках приложения."
        case .unauthorized: return "API-ключ не принят. Проверьте его в настройках."
        case .limit: return "Лимит запросов ПоискКино исчерпан. Попробуйте позже. Ваша коллекция доступна без интернета."
        case .server(let code): return "ПоискКино временно недоступен (\(code)). Попробуйте ещё раз."
        case .malformed: return "Не удалось прочитать ответ ПоискКино. Попробуйте ещё раз."
        }
    }
}
public actor MovieAPI {
    private let session: URLSession
    private let awardsDirectory: URL
    private var awardsMemory: [Int: MovieAwardsSnapshot] = [:]
    private var awardsInFlight: [Int: Task<MovieAwardsSnapshot, Error>] = [:]
    public init(session: URLSession = .shared, awardsDirectory: URL? = nil) {
        self.session = session
        self.awardsDirectory = awardsDirectory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ROOVIE/Awards", isDirectory: true)
    }
    public func search(_ query: String, page: Int = 1, key: String, europe: Bool) async throws -> SearchResponse {
        try await request("movie/search", items: [URLQueryItem(name: "query", value: query), .init(name: "page", value: String(page)), .init(name: "limit", value: "20")], key: key, europe: europe)
    }
    public func discover(key: String, europe: Bool) async throws -> SearchResponse {
        try await request("movie", items: [.init(name: "limit", value: "12"), .init(name: "type", value: "movie"), .init(name: "rating.kp", value: "8-10"), .init(name: "votes.kp", value: "100000-99999999"), .init(name: "sortField", value: "rating.kp"), .init(name: "sortType", value: "-1")], key: key, europe: europe)
    }
    public func movie(id: Int, key: String, europe: Bool) async throws -> Movie {
        try await request("movie/\(id)", items: [], key: key, europe: europe)
    }
    public func seasons(movieID: Int, key: String, europe: Bool) async throws -> [SeasonInfo] {
        var items: [URLQueryItem] = [
            .init(name: "movieId", value: String(movieID)), .init(name: "limit", value: "100"),
            .init(name: "sortField", value: "number"), .init(name: "sortType", value: "1")
        ]
        var seen = Set<String>()
        var result = [SeasonInfo]()
        while true {
            try Task.checkCancellation()
            let page: SeasonPage = try await request("season", items: items, key: key, europe: europe)
            result += page.docs.filter { $0.movieId == movieID }.map(\.summary)
            guard page.hasNext else { break }
            guard let cursor = page.next, !cursor.isEmpty, seen.insert(cursor).inserted else { throw APIError.malformed }
            items.removeAll { $0.name == "next" }
            items.append(.init(name: "next", value: cursor))
        }
        return Season.normalized(result).map { SeasonInfo(number: $0.id, episodesCount: $0.count) }
    }
    public func cachedAwards(movieID: Int) -> MovieAwardsSnapshot? {
        if let snapshot = awardsMemory[movieID] { return snapshot }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: awardsDirectory.appendingPathComponent("\(movieID).json")),
              let snapshot = try? decoder.decode(MovieAwardsSnapshot.self, from: data), snapshot.movieID == movieID else { return nil }
        awardsMemory[movieID] = snapshot
        return snapshot
    }
    public func awards(movieID: Int, force: Bool = false, key: String, europe: Bool) async throws -> MovieAwardsSnapshot {
        if !force, let cached = cachedAwards(movieID: movieID), !cached.fromMovieCard,
           (0..<(7 * 86_400)).contains(Date().timeIntervalSince(cached.fetchedAt)) { return cached }
        if let pending = awardsInFlight[movieID] { return try await pending.value }
        let task = Task {
            let page: MovieAwardsPage = try await request("movie/awards", items: [
                .init(name: "movieId", value: String(movieID)), .init(name: "limit", value: "250"),
                .init(name: "sortField", value: "nomination.award.year"), .init(name: "sortType", value: "-1")
            ], key: key, europe: europe)
            guard !page.hasNext || page.next != nil else { throw APIError.malformed }
            let snapshot = MovieAwardsSnapshot(movieID: movieID, items: page.docs.filter { $0.movieID == nil || $0.movieID == movieID }, next: page.next, hasNext: page.hasNext)
            storeAwards(snapshot)
            return snapshot
        }
        awardsInFlight[movieID] = task
        defer { awardsInFlight[movieID] = nil }
        return try await task.value
    }
    public func moreAwards(_ snapshot: MovieAwardsSnapshot, key: String, europe: Bool) async throws -> MovieAwardsSnapshot {
        guard snapshot.hasNext, let cursor = snapshot.next else { return snapshot }
        let page: MovieAwardsPage = try await request("movie/awards", items: [
            .init(name: "movieId", value: String(snapshot.movieID)), .init(name: "limit", value: "250"),
            .init(name: "next", value: cursor), .init(name: "sortField", value: "nomination.award.year"), .init(name: "sortType", value: "-1")
        ], key: key, europe: europe)
        guard !page.hasNext || (page.next != nil && page.next != cursor) else { throw APIError.malformed }
        var known = Set(snapshot.items.map(\.id))
        var updated = snapshot
        updated.items += page.docs.filter { ($0.movieID == nil || $0.movieID == snapshot.movieID) && known.insert($0.id).inserted }
        updated.next = page.next; updated.hasNext = page.hasNext
        storeAwards(updated)
        return updated
    }
    private func storeAwards(_ snapshot: MovieAwardsSnapshot) {
        awardsMemory[snapshot.movieID] = snapshot
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        do {
            try FileManager.default.createDirectory(at: awardsDirectory, withIntermediateDirectories: true)
            try data.write(to: awardsDirectory.appendingPathComponent("\(snapshot.movieID).json"), options: .atomic)
            let files = try FileManager.default.contentsOfDirectory(at: awardsDirectory, includingPropertiesForKeys: [.contentModificationDateKey]).filter { $0.pathExtension == "json" }
            if files.count > 500 {
                let oldest = files.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
                for file in oldest.prefix(files.count - 500) { try? FileManager.default.removeItem(at: file) }
            }
        } catch { /* A cache write failure must not hide awards already fetched. */ }
    }
    private func request<T: Decodable>(_ path: String, items: [URLQueryItem], key: String, europe: Bool) async throws -> T {
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw APIError.missingKey }
        var url = URLComponents(string: "https://\(europe ? "eu-api" : "api").poiskkino.dev/v1.5/\(path)")!
        if !items.isEmpty { url.queryItems = items }
        var request = URLRequest(url: url.url!); request.timeoutInterval = 25
        request.setValue(key, forHTTPHeaderField: "X-API-KEY")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.malformed }
        switch http.statusCode {
        case 200..<300: break
        case 401: throw APIError.unauthorized
        case 403, 429: throw APIError.limit
        default: throw APIError.server(http.statusCode)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.malformed }
    }
}
