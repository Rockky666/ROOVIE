import SwiftUI
import FilmCore

struct MarathonEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let initial: MovieMarathon
    @State private var name: String
    @State private var summary: String
    @State private var movies: [Movie]
    @State private var query = ""
    @State private var online = false
    @State private var results: [Movie] = []
    @State private var searching = false
    @State private var loadingMore = false
    @State private var page = 1
    @State private var pages = 1
    @State private var searchError: String?
    @State private var saveError: String?
    @State private var confirmsDiscard = false
    init(initial: MovieMarathon) {
        self.initial = initial
        _name = State(initialValue: initial.name)
        _summary = State(initialValue: initial.summary)
        _movies = State(initialValue: initial.movies)
    }
    private var dirty: Bool { name != initial.name || summary != initial.summary || movies != initial.movies }
    private var localMovies: [Movie] {
        var seen = Set<Int>()
        return (model.entries.map(\.movie) + model.franchiseMarathons.flatMap(\.movies)).filter {
            seen.insert($0.id).inserted && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || ($0.alternativeName?.localizedCaseInsensitiveContains(query) ?? false))
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(model.customMarathons.marathons.contains { $0.id == initial.id } ? "Изменить подборку" : "Своя подборка")
                    .font(.system(size: 24, weight: .bold))
                Spacer()
                Button("Отмена", action: cancel).buttonStyle(.plain).foregroundStyle(Palette.muted)
                Button("Сохранить", action: save).buttonStyle(AccentButton()).keyboardShortcut("s", modifiers: .command)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || movies.isEmpty)
            }
            VStack(alignment: .leading, spacing: 10) {
                TextField("Название подборки", text: $name).font(.system(size: 17, weight: .semibold)).textFieldStyle(.plain)
                TextField("Описание или заметка о порядке просмотра", text: $summary).font(.system(size: 12)).textFieldStyle(.plain).foregroundStyle(Palette.muted)
            }.padding(16).background(Palette.surface, in: RoundedRectangle(cornerRadius: 10))
            HStack(alignment: .top, spacing: 22) {
                selectedList.frame(maxWidth: .infinity)
                Rectangle().fill(Palette.line).frame(width: 1)
                moviePicker.frame(width: 390)
            }
        }.padding(28).frame(width: 1000, height: 730).background(Palette.background).foregroundStyle(Palette.text)
            .interactiveDismissDisabled(dirty)
            .onExitCommand(perform: cancel)
            .confirmationDialog("Закрыть без сохранения изменений?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Закрыть без сохранения", role: .destructive) { dismiss() }
                Button("Продолжить редактирование", role: .cancel) {}
            }
            .alert("Не удалось сохранить подборку", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("Понятно", role: .cancel) { saveError = nil }
            } message: { Text(saveError ?? "") }
            .task(id: "\(online):\(query)") { await search() }
    }
    private var selectedList: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Порядок просмотра").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(filmCountText(movies.count)).font(.system(size: 11)).foregroundStyle(Palette.muted)
            }
            ScrollView {
                LazyVStack(spacing: 7) {
                    ForEach(Array(movies.enumerated()), id: \.element.id) { index, movie in
                        HStack(spacing: 10) {
                            Text("\(index + 1)").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.muted).frame(width: 18)
                            PosterView(url: movie.thumbnailURL, title: movie.title).frame(width: 34, height: 51).clipShape(RoundedRectangle(cornerRadius: 4))
                            VStack(alignment: .leading, spacing: 5) {
                                Text(movie.title).font(.system(size: 12, weight: .medium)).lineLimit(2)
                                Text(movie.year.map(String.init) ?? "").font(.system(size: 10)).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength: 0)
                            VStack(spacing: 0) {
                                iconButton("chevron.up", title: "Переместить выше") { movies.swapAt(index, index - 1) }.disabled(index == 0)
                                iconButton("chevron.down", title: "Переместить ниже") { movies.swapAt(index, index + 1) }.disabled(index == movies.count - 1)
                            }
                            iconButton("xmark", title: "Убрать фильм") { movies.removeAll { $0.id == movie.id } }
                        }.padding(9).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
                    }
                    if movies.isEmpty {
                        Text("Добавьте фильмы справа, затем задайте свой порядок стрелками.")
                            .font(.system(size: 13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).padding(35)
                    }
                }
            }
            Text("Фильмы добавляются только в подборку. Личная коллекция и оценки сохраняются отдельно.")
                .font(.system(size: 11)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var moviePicker: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Добавить фильмы").font(.system(size: 14, weight: .semibold))
                Spacer()
                Toggle("Весь каталог", isOn: $online).toggleStyle(.switch).controlSize(.mini).font(.system(size: 11))
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField(online ? "Название фильма в ПоискКино" : "В коллекции и франшизах", text: $query).textFieldStyle(.plain)
            }.font(.system(size: 12)).padding(12).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8))
            if online && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Введите название для поиска в каталоге ПоискКино.").font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            if searching { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            if let searchError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(searchError).font(.system(size: 11)).foregroundStyle(Palette.muted)
                    Button("Повторить") { Task { await search() } }.buttonStyle(.plain).foregroundStyle(Palette.accent).font(.system(size: 12))
                }
            }
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(online ? results : localMovies) { movie in
                        pickerRow(movie)
                    }
                    if online && !searching && searchError == nil && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && results.isEmpty {
                        Text("Фильмы не найдены").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(20)
                    }
                    if online && page < pages {
                        Button { Task { await more() } } label: {
                            HStack { if loadingMore { ProgressView().controlSize(.mini) }; Text("Показать ещё") }
                        }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Palette.accent).disabled(loadingMore).padding(10)
                    }
                }
            }
        }
    }
    private func pickerRow(_ movie: Movie) -> some View {
        let added = movies.contains { $0.id == movie.id }
        return Button {
            if !added { movies.append(movie) }
        } label: {
            HStack(spacing: 11) {
                PosterView(url: movie.thumbnailURL, title: movie.title).frame(width: 34, height: 51).clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 5) {
                    Text(movie.title).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.text).lineLimit(2)
                    Text(movie.year.map(String.init) ?? "").font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle").font(.system(size: 18)).foregroundStyle(added ? Palette.accent : Palette.muted)
            }.padding(9).background(added ? Palette.accent.opacity(0.06) : Palette.surface, in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(added).accessibilityLabel("\(movie.title), \(movie.year.map(String.init) ?? ""), \(added ? "добавлен" : "добавить")")
    }
    private func iconButton(_ icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 10)).frame(width: 22, height: 22).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(Palette.muted).help(title).accessibilityLabel(title)
    }
    private func search() async {
        results = []; page = 1; pages = 1; searchError = nil; searching = false; loadingMore = false
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard online, !text.isEmpty else { return }
        searching = true
        do {
            try await Task.sleep(for: .milliseconds(400))
            let response = try await model.searchMarathonMovies(text)
            try Task.checkCancellation()
            results = response.docs; pages = min(response.pages ?? 1, 10); searching = false
        } catch is CancellationError {} catch {
            if !Task.isCancelled { searchError = AppModel.message(error); searching = false }
        }
    }
    private func more() async {
        guard online, !loadingMore, page < pages else { return }
        let text = query; let next = page + 1
        loadingMore = true
        defer { if query == text { loadingMore = false } }
        do {
            let response = try await model.searchMarathonMovies(text, page: next)
            guard query == text && online && !Task.isCancelled else { return }
            let ids = Set(results.map(\.id)); results += response.docs.filter { !ids.contains($0.id) }
            page = next
        } catch { if query == text && online { searchError = AppModel.message(error) } }
    }
    private func save() {
        let value = MovieMarathon(id: initial.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), summary: summary.trimmingCharacters(in: .whitespacesAndNewlines), groups: [MarathonGroup(title: "Мой порядок просмотра", movies: movies)])
        if model.saveMarathon(value) { model.notice = "Подборка сохранена"; dismiss() }
        else { saveError = model.error; model.error = nil }
    }
    private func cancel() { if dirty { confirmsDiscard = true } else { dismiss() } }
}
