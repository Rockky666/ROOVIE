import SwiftUI
import FilmCore
import Security
import UniformTypeIdentifiers

enum Keychain {
    static let poiskService = "dev.kadr.poiskkino"
    private static let service = "dev.roovie.tmdb"
    static func read(service: String = service) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "api-key",
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func save(_ value: String, service: String = service) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "api-key"]
        let data = Data(value.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query; add[kSecValueData as String] = data
            let result = SecItemAdd(add as CFDictionary, nil)
            guard result == errSecSuccess else { throw keychainError(result) }
        } else if status != errSecSuccess { throw keychainError(status) }
    }
    private static func keychainError(_ status: OSStatus) -> NSError {
        NSError(domain: "Keychain", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "Не удалось сохранить ключ в Связке ключей: \(SecCopyErrorMessageString(status, nil) as String? ?? String(status))"])
    }
}

enum Section: String, CaseIterable {
    case search, collection, watched, watchlist, marathon
    var title: String { switch self { case .search: return "Поиск"; case .collection: return "Коллекция"; case .watched: return "Просмотрено"; case .watchlist: return "Смотреть позже"; case .marathon: return "Марафон" } }
    var icon: String { switch self { case .search: return "magnifyingglass"; case .collection: return "square.grid.2x2"; case .watched: return "checkmark.circle"; case .watchlist: return "bookmark"; case .marathon: return "figure.run" } }
}
enum LibrarySort: String, CaseIterable { case newest = "Недавно добавлены", rating = "По моей оценке", title = "По названию" }

@MainActor final class AppModel: ObservableObject {
    @Published var document = LibraryDocument()
    @Published var section: Section = .collection
    @Published var query = ""
    @Published var results: [Movie] = []
    @Published var discoveries: [Movie] = []
    @Published var searching = false
    @Published var loadingMore = false
    @Published var searchError: String?
    @Published var error: String?
    @Published var notice: String?
    @Published var selectedMovie: Movie?
    @Published var showSettings = false
    @Published var sort: LibrarySort = .newest
    @Published var mediaFilter: MediaFilter { didSet { preferences.set(mediaFilter.rawValue, forKey: "collectionMediaFilter") } }
    @Published private(set) var coverWidth: Double
    @Published var key: String
    @Published var poiskKey: String
    @Published var supplementErrors: [Int: String] = [:]
    @Published private(set) var customMarathons = MarathonDocument()
    @Published private(set) var franchiseMarathons: [MovieMarathon] = []
    @Published var marathonDraft: MovieMarathon?
    private let marathonRepository: MarathonRepository
    private var canWriteMarathons = true
    private(set) var page = 1
    @Published private(set) var pages = 1
    private var searchTask: Task<Void, Never>?
    private let api = MovieAPI()
    private let poiskAPI = PoiskKinoAPI()
    let repository: LibraryRepository
    private let preferences: UserDefaults
    private var canWrite = true
    private var generation = UUID()
    private var didLoadDiscover = false

    init(repository: LibraryRepository = .standard, apiKey: String? = nil, preferences: UserDefaults = .standard) {
        self.repository = repository
        marathonRepository = MarathonRepository(fileURL: repository.fileURL.deletingLastPathComponent().appendingPathComponent("marathons.json"))
        self.preferences = preferences
        mediaFilter = MediaFilter(rawValue: preferences.string(forKey: "collectionMediaFilter") ?? "") ?? .all
        coverWidth = PosterSizing.clamped(preferences.object(forKey: "posterWidth") as? Double ?? PosterSizing.standard)
        key = apiKey ?? Keychain.read()
        poiskKey = Keychain.read(service: Keychain.poiskService)
        do { document = try repository.load() }
        catch {
            canWrite = false
            self.error = "Не удалось открыть коллекцию. Исходный файл сохранён без изменений. \(error.localizedDescription)"
        }
        do { franchiseMarathons = try MarathonCatalog.load() }
        catch { self.error = "Не удалось открыть готовые подборки: \(error.localizedDescription)" }
        do {
            customMarathons = try marathonRepository.load()
            if !FileManager.default.fileExists(atPath: marathonRepository.fileURL.path), canWrite {
                let oldIDs = preferences.array(forKey: "marathonMovieIDs") as? [Int] ?? []
                let oldMovies = MarathonPlan(movieIDs: oldIDs, library: document.entries).entries.map(\.movie)
                if !oldMovies.isEmpty {
                    let migrated = MovieMarathon(name: "Мой марафон", groups: [MarathonGroup(title: "Мой порядок просмотра", movies: oldMovies)])
                    let next = MarathonDocument(marathons: [migrated])
                    try marathonRepository.save(next); customMarathons = next
                }
            }
        } catch {
            canWriteMarathons = false
            self.error = "Не удалось открыть свои подборки. Исходный файл сохранён: \(error.localizedDescription)"
        }
    }
    var entries: [LibraryEntry] { document.entries }
    var watched: [LibraryEntry] { entries.filter { $0.status == .watched } }
    var watchlist: [LibraryEntry] { entries.filter { $0.status == .watchlist } }
    var average: Double? { document.averageWatchedRating }
    var filteredSectionEntries: [LibraryEntry] {
        let source = section == .collection || section == .watched ? watched : section == .watchlist ? watchlist : entries
        return source.filter { mediaFilter.includes($0.movie) }
    }
    var filteredAverage: Double? { LibraryDocument(entries: filteredSectionEntries).averageWatchedRating }
    func setCoverWidth(_ width: Double) {
        coverWidth = PosterSizing.clamped(width)
        preferences.set(coverWidth, forKey: "posterWidth")
    }
    var visibleEntries: [LibraryEntry] {
        let source = filteredSectionEntries
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = text.isEmpty ? source : source.filter {
            $0.movie.title.localizedCaseInsensitiveContains(text) || ($0.movie.alternativeName?.localizedCaseInsensitiveContains(text) ?? false)
        }
        return filtered.sorted {
            switch sort {
            case .newest: return $0.addedAt > $1.addedAt
            case .rating: return ($0.effectiveRating ?? 0) > ($1.effectiveRating ?? 0)
            case .title: return $0.movie.title.localizedStandardCompare($1.movie.title) == .orderedAscending
            }
        }
    }
    var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var allMarathons: [MovieMarathon] { franchiseMarathons + customMarathons.marathons }
    func saveMarathon(_ marathon: MovieMarathon) -> Bool {
        var next = customMarathons
        if let index = next.marathons.firstIndex(where: { $0.id == marathon.id }) { next.marathons[index] = marathon }
        else { next.marathons.append(marathon) }
        return commitMarathons(next)
    }
    func deleteMarathon(id: String) -> Bool {
        var next = customMarathons; next.marathons.removeAll { $0.id == id }
        return commitMarathons(next)
    }
    func addToMarathon(_ movie: Movie, id: String) {
        guard var value = customMarathons.marathons.first(where: { $0.id == id }), !value.movies.contains(where: { $0.id == movie.id }) else { return }
        if value.groups.isEmpty { value.groups = [MarathonGroup(title: "Мой порядок просмотра", movies: [])] }
        value.groups[value.groups.count - 1].movies.append(movie)
        if saveMarathon(value) { notice = "Добавлено в «\(value.name)»" }
    }
    private func commitMarathons(_ next: MarathonDocument) -> Bool {
        guard canWriteMarathons else { error = "Сохранение подборок приостановлено: не удалось прочитать существующий файл. Сохраните исходный файл перед восстановлением."; return false }
        do { try marathonRepository.save(next); customMarathons = next; return true }
        catch { self.error = "Не удалось сохранить подборку: \(error.localizedDescription)"; return false }
    }
    func searchMarathonMovies(_ query: String, page: Int = 1) async throws -> SearchResponse {
        let response = try await api.search(query, page: page, key: key)
        return SearchResponse(docs: linked(response.docs), total: response.total, pages: response.pages)
    }
    func toggleMarathonWatched(_ movie: Movie) {
        var value = entry(for: movie.id) ?? LibraryEntry(movie: movie, status: .watchlist, criteria: document.defaultCriteria.map { Criterion(name: $0) })
        value.status = value.status == .watched ? .watchlist : .watched
        if value.status == .watchlist { value.watchedAt = nil }
        _ = save(value)
    }
    func entry(for id: Int) -> LibraryEntry? { entries.first { $0.id == id } }
    func changeSection(_ value: Section) {
        section = value; query = ""; searchTask?.cancel(); generation = UUID()
        searching = false; results = []; searchError = nil
    }
    func queryChanged() {
        searchTask?.cancel(); generation = UUID()
        guard section == .search else { return }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        results = []; searchError = nil; pages = 1; page = 1
        guard !text.isEmpty else { searching = false; return }
        searching = true
        let token = generation
        searchTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(400))
                guard let self else { return }
                let response = try await self.api.search(text, key: self.key)
                try Task.checkCancellation()
                guard self.generation == token else { return }
                self.results = self.linked(response.docs); self.pages = min(response.pages ?? 1, 10); self.searching = false
            } catch is CancellationError {} catch {
                guard let self, self.generation == token, !Task.isCancelled else { return }
                self.searchError = Self.message(error); self.searching = false
            }
        }
    }
    func loadMore() async {
        guard !loadingMore, page < pages, !searching else { return }
        loadingMore = true
        let token = generation; let text = query; let next = page + 1
        defer { loadingMore = false }
        do {
            let response = try await api.search(text, page: next, key: key)
            guard token == generation else { return }
            let ids = Set(results.map(\.id))
            results += linked(response.docs).filter { !ids.contains($0.id) }; page = next
        } catch { if token == generation { searchError = Self.message(error) } }
    }
    func loadDiscover(force: Bool = false) async {
        guard !didLoadDiscover || force else { return }
        didLoadDiscover = true; searching = true; searchError = nil
        do {
            let response = try await api.discover(key: key)
            discoveries = linked(response.docs)
        } catch { if !hasQuery { searchError = Self.message(error) } }
        if !hasQuery { searching = false }
    }
    func details(for movie: Movie) async throws -> Movie {
        let previous = entry(for: movie.id)?.movie ?? movie
        var result = try await api.details(for: movie, key: key)
        result.poiskkinoID = previous.poiskkinoID
        if previous.poiskkinoUpdatedAt != nil || previous.tmdbID == nil {
            result.rating = previous.rating; result.votes = previous.votes; result.watchability = previous.watchability
            result.poiskkinoUpdatedAt = previous.poiskkinoUpdatedAt
        }
        do {
            result = try await poiskAPI.enrich(result, key: poiskKey)
            supplementErrors[movie.id] = nil
        } catch {
            if let cached = await poiskAPI.cached(for: result) { result = cached.applying(to: result) }
            if !Task.isCancelled { supplementErrors[movie.id] = error.localizedDescription }
        }
        return result
    }
    private func linked(_ movies: [Movie]) -> [Movie] {
        let pool = Array(Dictionary((entries.map(\.movie) + franchiseMarathons.flatMap(\.movies) + customMarathons.marathons.flatMap(\.movies)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values)
        return movies.map { item in
            let matches = pool.filter { old in
                if let id = old.tmdbID { return id == item.tmdbID && old.tmdbMediaType == item.tmdbMediaType }
                return old.matchesLegacy(item)
            }
            guard matches.count == 1, let old = matches.first else { return item }
            var mapped = item; mapped.id = old.id
            return mapped
        }
    }
    @discardableResult func save(_ entry: LibraryEntry) -> Bool {
        var next = document
        var updated = entry; updated.updatedAt = Date()
        if updated.status == .watched && updated.watchedAt == nil { updated.watchedAt = Date() }
        if let i = next.entries.firstIndex(where: { $0.id == entry.id }) { next.entries[i] = updated }
        else { next.entries.insert(updated, at: 0) }
        return commit(next)
    }
    @discardableResult func remove(id: Int) -> Bool {
        var next = document; next.entries.removeAll { $0.id == id }
        let saved = commit(next)
        return saved
    }
    func saveDefaultCriteria(_ names: [String]) {
        var next = document; next.defaultCriteria = names
        if commit(next) { notice = "Набор сохранён для следующих фильмов" }
    }
    @discardableResult private func commit(_ next: LibraryDocument) -> Bool {
        guard canWrite else { error = "Сохранение приостановлено: не удалось прочитать существующую коллекцию. Откройте папку данных в настройках и сохраните исходный файл перед восстановлением."; return false }
        do { try repository.save(next); document = next; return true }
        catch { self.error = "Не удалось сохранить коллекцию: \(error.localizedDescription)"; return false }
    }
    func saveSettings(key value: String, poiskKey poiskValue: String) -> Bool {
        do {
            try Keychain.save(poiskValue, service: Keychain.poiskService)
            poiskKey = poiskValue.trimmingCharacters(in: .whitespacesAndNewlines)
            try Keychain.save(value); key = value.trimmingCharacters(in: .whitespacesAndNewlines)
            searchTask?.cancel(); didLoadDiscover = false
            Task { await loadDiscover(force: true); if hasQuery { queryChanged() } }
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    func exportLibrary() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "ROOVIE — коллекция.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try repository.encode(document).write(to: url, options: .atomic); notice = "Коллекция экспортирована" }
        catch { self.error = error.localizedDescription }
    }
    func importLibrary() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let incoming = try repository.decode(Data(contentsOf: url))
            let merged = try repository.merging(incoming, into: document)
            if commit(merged) { notice = "Коллекции объединены: \(document.entries.count) фильмов" }
        } catch { self.error = "Не удалось импортировать коллекцию: \(error.localizedDescription)" }
    }
    static func message(_ error: Error) -> String {
        if let urlError = error as? URLError {
            if urlError.code == .notConnectedToInternet || urlError.code == .networkConnectionLost { return "Нет подключения к интернету. Ваша коллекция по-прежнему доступна." }
            if urlError.code == .timedOut { return "TMDb не ответил вовремя. Попробуйте ещё раз." }
        }
        return error.localizedDescription
    }
}
