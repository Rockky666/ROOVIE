import Foundation

public enum MovieDetailsError: LocalizedError {
    case tmdb(String), poiskKino(String)
    public var errorDescription: String? {
        switch self {
        case .tmdb(let reason): return "Не удалось загрузить данные TMDb. \(reason)"
        case .poiskKino(let reason): return "Не удалось загрузить данные ПоискКино. \(reason)"
        }
    }
}

/// Returns a complete card only after both providers succeed. Cached supplemental
/// data must not turn a failed provider request into a successful card load.
public actor MovieDetailsAPI {
    private let tmdb: MovieAPI
    private let poiskKino: PoiskKinoAPI
    public init(tmdb: MovieAPI = MovieAPI(), poiskKino: PoiskKinoAPI = PoiskKinoAPI()) {
        self.tmdb = tmdb; self.poiskKino = poiskKino
    }
    public func details(for source: Movie, tmdbKey: String, poiskKinoKey: String) async throws -> Movie {
        var primary: Movie
        do {
            primary = try await tmdb.details(for: source, key: tmdbKey)
            try Task.checkCancellation()
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw MovieDetailsError.tmdb(error.localizedDescription)
        }
        primary.poiskkinoID = source.poiskkinoID
        do {
            let complete = try await poiskKino.enrich(primary, key: poiskKinoKey, force: true)
            try Task.checkCancellation()
            return complete
        } catch {
            if Task.isCancelled || error is CancellationError { throw CancellationError() }
            throw MovieDetailsError.poiskKino(error.localizedDescription)
        }
    }
}
