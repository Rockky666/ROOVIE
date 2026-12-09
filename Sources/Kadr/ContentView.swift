import SwiftUI
import FilmCore

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @FocusState private var searchFocused: Bool
    @State private var showsCollectionSearch = false
    private let headerHeight: CGFloat = 128
    private var columns: [GridItem] { [GridItem(.adaptive(minimum: model.coverWidth, maximum: model.coverWidth * 1.4), spacing: 22, alignment: .top)] }
    var body: some View {
        ZStack(alignment: .top) {
            Group {
                if model.section == .marathon {
                    MarathonView(topInset: headerHeight).environmentObject(model)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if model.section == .search { searchHeader } else { libraryHeader }
                            if model.section == .search, let error = model.searchError { errorBanner(error).padding(.bottom, 24) }
                            movies
                        }.padding(.horizontal, 30).padding(.top, headerHeight + 20).padding(.bottom, 40)
                    }.scrollIndicators(.hidden)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            LinearGradient(stops: [
                .init(color: Palette.background, location: 0),
                .init(color: Palette.background.opacity(0.95), location: 0.3),
                .init(color: Palette.background.opacity(0.65), location: 0.6),
                .init(color: Palette.background.opacity(0.25), location: 0.82),
                .init(color: Palette.background.opacity(0), location: 1)
            ], startPoint: .top, endPoint: .bottom)
                .frame(height: headerHeight + 32)
                .allowsHitTesting(false).accessibilityHidden(true)
            header
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.background).foregroundStyle(Palette.text)
            .ignoresSafeArea(.container, edges: .top)
            .sheet(item: $model.selectedMovie) { MovieDetailView(movie: $0).environmentObject(model) }
            .sheet(item: $model.marathonDraft) { MarathonEditor(initial: $0).environmentObject(model) }
            .sheet(isPresented: $model.showSettings) { SettingsView().environmentObject(model) }
            .alert("Не удалось выполнить действие", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("Понятно", role: .cancel) { model.error = nil }
            } message: { Text(model.error ?? "") }
            .overlay(alignment: .bottom) {
                if let notice = model.notice {
                    Label(notice, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium)).padding(14)
                        .background(Palette.elevated, in: Capsule()).padding(.bottom, 24)
                        .task(id: notice) {
                            try? await Task.sleep(for: .seconds(3))
                            if !Task.isCancelled && model.notice == notice { model.notice = nil }
                        }
                }
            }
            .onChange(of: model.query) { _, _ in model.queryChanged() }
            .onChange(of: model.section) { _, section in
                showsCollectionSearch = false; searchFocused = false
                if section == .search {
                    Task { await model.loadDiscover() }
                    Task { await Task.yield(); searchFocused = true }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .focusMovieSearch)) { _ in openSearch() }
            .task { if model.section == .search { await model.loadDiscover(); searchFocused = true } }
    }
    private var header: some View {
        ZStack {
            HStack {
                Button { model.changeSection(.collection) } label: {
                    Text("ROOVIE").font(.system(size: 40, weight: .bold)).tracking(-0.2)
                        .foregroundStyle(Palette.logoGradient).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Открыть коллекцию")
                Spacer()
                HStack(spacing: 9) {
                    Button(action: openSearch) {
                        HStack(spacing: 9) {
                            Image(systemName: "magnifyingglass").font(.system(size: 14))
                            Text("Найти фильм").font(.system(size: 13, weight: .medium))
                            Text("⌘ K").font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.muted)
                                .padding(.horizontal, 6).padding(.vertical, 3)
                        }.padding(.horizontal, 14).frame(height: 42).contentShape(Capsule())
                    }.buttonStyle(TopBarControlStyle()).help("Найти фильм · ⌘K")
                    Button { model.showSettings = true } label: {
                        Image(systemName: "gearshape").font(.system(size: 18, weight: .regular))
                            .frame(width: 42, height: 42).contentShape(Circle())
                    }.buttonStyle(TopBarControlStyle()).help("Настройки · ⌘,")
                }
            }
            HStack(spacing: 2) {
                navigationItem(.collection)
                navigationItem(.watchlist)
                navigationItem(.marathon)
            }.padding(4).roovieGlass().offset(x: -40)
        }.frame(height: 48).padding(.horizontal, 34).padding(.top, 44).padding(.bottom, 36)
    }
    private func navigationItem(_ section: Section) -> some View {
        NavigationPill(title: section.title, icon: section.icon,
            selected: model.section == section || (section == .collection && model.section == .watched)) {
                model.changeSection(section)
            }
    }
    private var libraryHeader: some View {
        let later = model.section == .watchlist
        let count = model.filteredSectionEntries.count
        let planned = MarathonPlan(movieIDs: model.filteredSectionEntries.map(\.id), library: model.entries)
        return HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 5) {
                    Text(later ? "Смотреть позже" : "В коллекции").font(.system(size: 24, weight: .bold))
                    Text("\(count)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.accent).padding(.top, 2)
                }
                HStack(alignment: .bottom, spacing: 34) {
                    stat("\(count)", later ? "В планах" : "Просмотрено")
                    if later { stat(planned.durationText, "Время просмотра", width: 180, numberSize: 30) }
                    else { stat(model.filteredAverage?.ratingText ?? "—", "Ср. оценка") }
                }.padding(.top, 28)
            }
            Spacer(minLength: 0)
            libraryTools.fixedSize(horizontal: true, vertical: false)
        }.padding(.horizontal, 8).padding(.bottom, 24)
    }
    private func stat(_ value: String, _ title: String, width: CGFloat = 110, numberSize: CGFloat = 38) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: numberSize, weight: .bold)).foregroundStyle(Palette.accent).monospacedDigit()
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
        }.frame(width: width)
    }
    private var libraryTools: some View {
        VStack(alignment: .trailing, spacing: 12) {
            HStack(spacing: 16) {
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Button {
                        showsCollectionSearch.toggle()
                        if !showsCollectionSearch { model.query = "" }
                        searchFocused = showsCollectionSearch
                    } label: { Image(systemName: "magnifyingglass").frame(width: 30, height: 32).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help("Поиск в своей коллекции")
                    Menu {
                        ForEach(LibrarySort.allCases, id: \.self) { sort in
                            Button { model.sort = sort } label: {
                                if model.sort == sort { Label(sort.rawValue, systemImage: "checkmark") }
                                else { Text(sort.rawValue) }
                            }
                        }
                    } label: { Image(systemName: "arrow.up.arrow.down").frame(width: 28, height: 32) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Сортировать коллекцию")
                }.foregroundStyle(Palette.muted)
                CoverSizeControl().environmentObject(model)
            }
            MediaFilterControl(selection: $model.mediaFilter)
            if showsCollectionSearch {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                    TextField("Найти в коллекции", text: $model.query).textFieldStyle(.plain).focused($searchFocused)
                    if !model.query.isEmpty {
                        Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(Palette.muted)
                    }
                }.font(.system(size: 12)).padding(.horizontal, 12).frame(width: 300, height: 34)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
    private var searchHeader: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Найти фильм").font(.system(size: 26, weight: .bold))
                Spacer()
                Button("Вернуться в коллекцию") { model.changeSection(.collection) }
                    .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Название фильма", text: $model.query).textFieldStyle(.plain).font(.system(size: 14))
                    .focused($searchFocused).onSubmit { model.queryChanged() }.accessibilityLabel("Поиск фильма")
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(Palette.muted)
                }
            }.padding(.horizontal, 16).frame(height: 50).background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(searchFocused ? Palette.accent.opacity(0.5) : Palette.line, lineWidth: 1) }
            HStack {
                Text(model.hasQuery ? "Результаты поиска" : "Любимые зрителями").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("ПОИСККИНО").font(.system(size: 8, weight: .medium)).tracking(1.5).foregroundStyle(Palette.muted)
            }
        }.padding(.horizontal, 8).padding(.bottom, 24)
    }
    @ViewBuilder private var movies: some View {
        let search = model.section == .search
        let values = search ? (model.hasQuery ? model.results : model.discoveries) : model.visibleEntries.map(\.movie)
        if search && model.searching && values.isEmpty {
            VStack(spacing: 14) { DotSpinner(size: 34); Text("Ищем фильмы…").font(.system(size: 12)).foregroundStyle(Palette.muted) }
                .frame(maxWidth: .infinity).padding(.vertical, 80)
        } else if values.isEmpty && (!search || model.searchError == nil) {
            VStack(spacing: 0) {
                EmptyState(icon: model.hasQuery ? "magnifyingglass" : model.section.icon,
                    title: model.hasQuery ? "Совпадений нет" : model.mediaFilter != .all && !search ? "Здесь пока пусто" : model.section == .watchlist ? "Пока нет фильмов на потом" : "Добавьте первый фильм",
                    description: model.hasQuery ? "Попробуйте другое название." : model.mediaFilter != .all && !search ? "Добавьте тайтл нужного типа или переключитесь на «Все»." : "Найдите фильм и сохраните его в свою коллекцию.")
                if !search && model.mediaFilter != .all && !model.hasQuery {
                    Button("Показать все типы") { model.mediaFilter = .all }.buttonStyle(AccentButton(secondary: true)).padding(.bottom, 12)
                }
                if !model.hasQuery { Button("Найти фильм", action: openSearch).buttonStyle(AccentButton()) }
            }
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 30) {
                ForEach(values) { movie in
                    MovieCard(movie: movie, entry: model.entry(for: movie.id), isCollection: !search) { model.selectedMovie = movie }
                        .contextMenu {
                            Menu("Добавить в подборку") {
                                Button("Новая подборка…") { model.marathonDraft = MovieMarathon(name: "", groups: [MarathonGroup(title: "Мой порядок просмотра", movies: [movie])]) }
                                ForEach(model.customMarathons.marathons) { value in
                                    Button(value.name) { model.addToMarathon(movie, id: value.id) }.disabled(value.movies.contains { $0.id == movie.id })
                                }
                            }
                        }
                }
            }
            if search && model.hasQuery && model.page < model.pages {
                HStack {
                    Spacer()
                    Button { Task { await model.loadMore() } } label: { HStack { if model.loadingMore { DotSpinner(size: 16) }; Text("Показать ещё") } }
                        .buttonStyle(AccentButton(secondary: true)).disabled(model.loadingMore)
                    Spacer()
                }.padding(.top, 24)
            }
        }
    }
    private func openSearch() {
        if model.section != .search { model.changeSection(.search) }
        Task { await Task.yield(); searchFocused = true }
    }
    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wifi.exclamationmark").foregroundStyle(Palette.accent)
            Text(message).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
            Button(model.key.isEmpty ? "Настройки" : "Повторить") {
                if model.key.isEmpty { model.showSettings = true }
                else if model.hasQuery { model.queryChanged() }
                else { Task { await model.loadDiscover(force: true) } }
            }.buttonStyle(.plain).foregroundStyle(Palette.accent).font(.system(size: 12, weight: .semibold))
        }.padding(16).background(Palette.surface, in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct NavigationPill: View {
    let title: String
    let icon: String
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: icon).font(.system(size: 12)); Text(title).font(.system(size: 13, weight: .semibold)) }
                .foregroundStyle(selected ? Palette.accent : Palette.muted).padding(.horizontal, 14).frame(height: 36)
                .background(hovered ? Color.white.opacity(0.05) : .clear, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .animation(.easeInOut(duration: 0.14), value: hovered)
    }
}

struct TopBarControlStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Control(configuration: configuration) }
    private struct Control: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovered = false
        var body: some View {
            configuration.label.foregroundStyle(Palette.text)
                .roovieGlass()
                .overlay { Capsule().stroke(Color.white.opacity(hovered ? 0.25 : 0), lineWidth: 0.8) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .onHover { hovered = $0 }.animation(.easeInOut(duration: 0.14), value: hovered)
        }
    }
}

struct MovieCard: View {
    let movie: Movie
    let entry: LibraryEntry?
    let isCollection: Bool
    let action: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                PosterView(url: movie.thumbnailURL, title: movie.title)
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        if isCollection {
                            if let rating = entry?.effectiveRating {
                                ratingBadge(rating, personal: true)
                            } else {
                                Text("Без оценки").font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.muted)
                                    .padding(.horizontal, 8).padding(.vertical, 6).background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 6)).padding(9)
                            }
                        } else if let rating = movie.rating?.kp, rating > 0 {
                            ratingBadge(rating, personal: false)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if isCollection, let mark = entry?.episodeProgress {
                            Text(mark.season == 0 ? "Спец. \(mark.episode)" : "С\(mark.season) · Э\(mark.episode)")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 9).padding(.vertical, 6).background(.black.opacity(0.80), in: Capsule()).padding(9)
                        } else if let entry, entry.status == .watchlist || (!isCollection && entry.effectiveRating != nil) {
                            let personalRating = isCollection ? nil : entry.effectiveRating
                            HStack(spacing: 5) {
                                Image(systemName: entry.status.icon)
                                Text(isCollection ? entry.status.title : entry.effectiveRating.map { "Моя оценка · \($0.ratingText)" } ?? entry.status.title)
                            }.font(.system(size: 10, weight: .semibold)).foregroundStyle(personalRating == nil ? Palette.accent : .white)
                                .padding(.horizontal, 9).padding(.vertical, 7).background(Palette.ratingBackground(personalRating), in: Capsule()).padding(9)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).stroke(hovered ? Palette.accent.opacity(0.6) : Palette.line, lineWidth: 1) }
                    .shadow(color: .black.opacity(hovered ? 0.3 : 0), radius: 12, y: 6)
                Text(movie.title).font(.system(size: 12, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(Palette.text)
                Text([movie.year.map(String.init), movie.genres?.first?.name].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(1)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.accessibilityLabel("\(movie.title), \(movie.year.map(String.init) ?? ""). Открыть фильм")
    }
    private func ratingBadge(_ rating: Double, personal: Bool) -> some View {
        HStack(spacing: 4) {
            if personal { Image(systemName: "star.fill").font(.system(size: 9)) }
            Text(rating.ratingText).font(.system(size: 11, weight: .bold, design: .rounded))
        }.foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Palette.ratingBackground(rating), in: RoundedRectangle(cornerRadius: 6)).padding(9)
            .help(personal ? "Моя оценка: \(rating.ratingText)" : "Рейтинг Кинопоиска: \(rating.ratingText)")
    }
}
struct PosterView: View {
    let url: URL?
    let title: String
    @State private var poster: CachedPoster?
    @State private var loading = false
    init(url: URL?, title: String) {
        self.url = url
        self.title = title
        _poster = State(initialValue: url.flatMap { PosterCache.shared.memoryImage(for: $0) })
    }
    var body: some View {
        GeometryReader { geometry in
            Group {
                if let poster { Image(decorative: poster.image, scale: 1).resizable().scaledToFill() }
                else {
                    ZStack {
                        LinearGradient(colors: [Palette.elevated, Palette.sidebar], startPoint: .topLeading, endPoint: .bottomTrailing)
                        VStack(spacing: 14) {
                            if loading { DotSpinner(size: 28) }
                            else { Image(systemName: "film").font(.system(size: 28, weight: .ultraLight)) }
                            Text(title).font(.system(size: 16, weight: .medium)).multilineTextAlignment(.center).lineLimit(4)
                        }.foregroundStyle(Palette.muted).padding(20)
                    }
                }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }.accessibilityHidden(true)
            .task(id: url) {
                poster = url.flatMap { PosterCache.shared.memoryImage(for: $0) }
                loading = false
                guard poster == nil, let url else { return }
                loading = true
                defer { loading = false }
                do {
                    let loaded = try await PosterCache.shared.image(for: url)
                    guard !Task.isCancelled else { return }
                    poster = loaded
                } catch { /* Show the existing placeholder; a later appearance can retry. */ }
            }
    }
}
