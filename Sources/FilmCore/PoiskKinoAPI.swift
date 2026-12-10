import Foundation

public enum PoiskKinoError: LocalizedError {
    case missingKey, unauthorized, limit, server(Int), malformed, notFound
    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Добавьте ключ ПоискКино для оценок КП/IMDb и площадок просмотра."
        case .unauthorized: return "ПоискКино не принял API-ключ."
        case .limit: return "Лимит запросов ПоискКино исчерпан."
        case .server(let code): return "ПоискКино недоступен (\(code))."
        case .malformed: return "Не удалось прочитать ответ ПоискКино."
        case .notFound: return "В ПоискКино не найдено однозначное совпадение для этой карточки."
        }
    }
}

public struct PoiskKinoSupplement: Codable, Sendable {
    public var movieID: Int
    public var rating: PublicRating?
    public var votes: MovieVotes?
    public var watchability: Watchability?
    public var fetchedAt: Date

    public func applying(to movie: Movie) -> Movie {
        var result = movie
        result.poiskkinoID = movieID
        result.rating = rating; result.votes = votes; result.watchability = watchability
        result.poiskkinoUpdatedAt = fetchedAt
        return result
    }
}

public actor PoiskKinoAPI {
    private let session: URLSession
    private let directory: URL
    private var memory: [String: PoiskKinoSupplement] = [:]
    public init(session: URLSession = .shared, directory: URL? = nil) {
        self.session = session
        self.directory = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ROOVIE/PoiskKino")
    }
    private func reference(_ movie: Movie) -> String {
        if let id = movie.tmdbID, let type = movie.tmdbMediaType { return "\(type.rawValue)-\(id)" }
        return "legacy-\(movie.id)"
    }
    public func cached(for movie: Movie) -> PoiskKinoSupplement? {
        let ref = reference(movie)
        if let cached = memory[ref] { return cached }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(ref + ".json")),
              let value = try? decoder.decode(PoiskKinoSupplement.self, from: data), value.movieID > 0 else { return nil }
        memory[ref] = value
        return value
    }
    public func enrich(_ movie: Movie, key: String, force: Bool = false) async throws -> Movie {
        if !force, let cached = cached(for: movie), (0..<86_400).contains(Date().timeIntervalSince(cached.fetchedAt)) {
            return cached.applying(to: movie)
        }
        let record: Record
        var cardLoaded = false
        if let id = movie.poiskkinoID ?? ((movie.id > 0 && movie.id < 1_000_000_000) ? movie.id : nil) {
            record = try await request("movie/\(id)", items: [], key: key)
            cardLoaded = true
            guard record.id == id else { throw PoiskKinoError.notFound }
            if let imdb = movie.imdbID, let found = record.externalId?.imdb, imdb != found { throw PoiskKinoError.notFound }
        } else if let imdb = movie.imdbID, imdb.hasPrefix("tt"), imdb.dropFirst(2).allSatisfy(\.isNumber) {
            let page: Page = try await request("movie", items: [.init(name: "externalId.imdb", value: imdb), .init(name: "limit", value: "10")], key: key)
            let candidates = page.docs.filter { ($0.externalId?.imdb == nil || $0.externalId?.imdb == imdb) && $0.isEpisodic == movie.isEpisodic }
            guard candidates.count == 1, let found = candidates.first else { throw PoiskKinoError.notFound }
            record = found
        } else if let id = movie.tmdbID {
            let page: Page = try await request("movie", items: [.init(name: "externalId.tmdb", value: String(id)), .init(name: "isSeries", value: movie.isEpisodic ? "true" : "false"), .init(name: "limit", value: "10")], key: key)
            let candidates = page.docs.filter { ($0.externalId?.tmdb == nil || $0.externalId?.tmdb == id) && $0.isEpisodic == movie.isEpisodic }
            guard candidates.count == 1, let found = candidates.first else { throw PoiskKinoError.notFound }
            record = found
        } else { throw PoiskKinoError.notFound }
        guard record.id > 0 else { throw PoiskKinoError.malformed }
        // Search results can omit fields. Fetch the matched card before replacing saved values.
        var full = record
        if !cardLoaded { full = try await request("movie/\(record.id)", items: [], key: key) }
        if let imdb = movie.imdbID { guard full.externalId?.imdb == imdb else { throw PoiskKinoError.notFound } }
        else if let id = movie.tmdbID, movie.poiskkinoID == nil, !cardLoaded {
            guard full.externalId?.tmdb == id else { throw PoiskKinoError.notFound }
        }
        guard full.id == record.id else { throw PoiskKinoError.malformed }
        let value = PoiskKinoSupplement(movieID: full.id, rating: full.rating, votes: full.votes, watchability: full.watchability ?? Watchability(items: []), fetchedAt: Date())
        store(value, for: movie)
        return value.applying(to: movie)
    }
    private func store(_ value: PoiskKinoSupplement, for movie: Movie) {
        memory[reference(movie)] = value
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoder.encode(value).write(to: directory.appendingPathComponent(reference(movie) + ".json"), options: .atomic)
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]).filter { $0.pathExtension == "json" }
            if files.count > 500 {
                let sorted = files.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
                for file in sorted.prefix(files.count - 500) { try? FileManager.default.removeItem(at: file) }
            }
        } catch { /* The cache is optional. Keep the successful response in memory. */ }
    }
    private struct ExternalID: Decodable { let imdb: String?; let tmdb: Int? }
    private struct Record: Decodable {
        let id: Int; let externalId: ExternalID?; let isSeries: Bool?; let type: String?; let typeNumber: Int?
        let rating: PublicRating?; let votes: MovieVotes?; let watchability: Watchability?
        var isEpisodic: Bool { isSeries == true || ["tv-series", "animated-series", "tv-show"].contains(type ?? "") || [2,5,6].contains(typeNumber ?? 0) }
    }
    private struct Page: Decodable { let docs: [Record] }
    private func request<T: Decodable>(_ path: String, items: [URLQueryItem], key: String) async throws -> T {
        let credential = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !credential.isEmpty else { throw PoiskKinoError.missingKey }
        var url = URLComponents(string: "https://api.poiskkino.dev/v1.5/\(path)")!
        if !items.isEmpty { url.queryItems = items }
        var request = URLRequest(url: url.url!); request.timeoutInterval = 20
        request.setValue(credential, forHTTPHeaderField: "X-API-KEY")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw PoiskKinoError.malformed }
        switch http.statusCode {
        case 200..<300: break
        case 401: throw PoiskKinoError.unauthorized
        case 403,429: throw PoiskKinoError.limit
        default: throw PoiskKinoError.server(http.statusCode)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw PoiskKinoError.malformed }
    }
}
