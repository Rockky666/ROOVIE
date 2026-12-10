import Foundation

public enum APIError: LocalizedError {
    case missingKey, unauthorized, limit, server(Int), malformed, ambiguousMatch
    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Добавьте API-ключ или Read Access Token TMDb в настройках приложения."
        case .unauthorized: return "Ключ TMDb не принят. Проверьте его в настройках."
        case .limit: return "Лимит запросов TMDb исчерпан. Попробуйте позже."
        case .server(let code): return "TMDb временно недоступен (\(code))."
        case .malformed: return "Не удалось прочитать ответ TMDb."
        case .ambiguousMatch: return "Не удалось однозначно сопоставить сохранённую карточку с TMDb. Сохранённые данные доступны без обновления."
        }
    }
}
public actor MovieAPI {
    private let session: URLSession
    private var resolved: [Int: Movie] = [:]
    public init(session: URLSession = .shared) { self.session = session }

    public func search(_ query: String, page: Int = 1, key: String) async throws -> SearchResponse {
        let result: TMDbPage = try await request("search/multi", items: [.init(name: "query", value: query), .init(name: "page", value: String(page)), .init(name: "include_adult", value: "false")], key: key)
        return SearchResponse(docs: result.results.compactMap { $0.movie() }, total: result.total_results, pages: result.total_pages)
    }
    public func discover(key: String) async throws -> SearchResponse {
        let result: TMDbPage = try await request("movie/popular", items: [], key: key)
        return SearchResponse(docs: result.results.compactMap { $0.movie(as: .movie) }, total: result.total_results, pages: result.total_pages)
    }
    public func details(for source: Movie, key: String) async throws -> Movie {
        var match = resolved[source.id] ?? source
        if match.tmdbID == nil {
            let response = try await search(source.title, key: key)
            let candidates = response.docs.filter { $0.matchesLegacy(source) }
            guard candidates.count == 1, let first = candidates.first else { throw APIError.ambiguousMatch }
            match = first
        }
        guard let id = match.tmdbID, id > 0, let kind = match.tmdbMediaType else { throw APIError.malformed }
        let data: TMDbTitle = try await request("\(kind.rawValue)/\(id)", items: [.init(name: "append_to_response", value: "credits,external_ids,videos,watch/providers," + (kind == .movie ? "release_dates" : "content_ratings"))], key: key)
        guard var movie = data.movie(as: kind), movie.tmdbID == id else { throw APIError.malformed }
        movie.id = source.id
        movie.awards = source.awards; movie.awardsSnapshot = source.awardsSnapshot
        resolved[source.id] = movie
        return movie
    }
    private func request<T: Decodable>(_ path: String, items: [URLQueryItem], key: String) async throws -> T {
        let credential = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !credential.isEmpty else { throw APIError.missingKey }
        var url = URLComponents(string: "https://api.themoviedb.org/3/\(path)")!
        var query = items + [.init(name: "language", value: "ru-RU")]
        let v3 = credential.count == 32 && credential.allSatisfy(\.isHexDigit)
        if v3 { query.append(.init(name: "api_key", value: credential)) }
        url.queryItems = query
        var request = URLRequest(url: url.url!); request.timeoutInterval = 25
        if !v3 { request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.malformed }
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw APIError.unauthorized
        case 429: throw APIError.limit
        default: throw APIError.server(http.statusCode)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.malformed }
    }
}
