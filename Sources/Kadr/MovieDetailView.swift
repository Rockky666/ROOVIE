import SwiftUI
import FilmCore

struct MovieDetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let movie: Movie
    @State private var fullMovie: Movie?
    @State private var draft: LibraryEntry?
    @State private var status: WatchStatus?
    @State private var dirty = false
    @State private var showPlatforms = false
    @State private var loadingSeasons = false
    @State private var showAdvanced = false
    @State private var showDiscard = false
    @State private var showDelete = false
    @State private var detailsError: String?
    @State private var loadingDetails = false
    @State private var awards: MovieAwardsSnapshot?
    @State private var loadingAwards = false
    @State private var awardsError: String?
    private var film: Movie { fullMovie ?? movie }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("КАРТОЧКА ФИЛЬМА", systemImage: "film").font(.system(size: 9, weight: .medium)).tracking(1.8).foregroundStyle(Palette.muted)
                Spacer()
                Button(action: requestClose) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28).background(Palette.elevated, in: Circle()) }.buttonStyle(.plain).help("Закрыть")
            }.padding(.horizontal, 28).padding(.vertical, 18)
            Rectangle().fill(Palette.line).frame(height: 1)
            if let draft {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            HStack(alignment: .top, spacing: 24) {
                                PosterView(url: film.posterURL, title: film.title).frame(width: 174, height: 261).clipShape(RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 13) {
                                    if let year = film.year { Text("\(String(year))\(" · " + (film.mediaKind == .movie ? "ФИЛЬМ" : film.mediaKind == .series ? "СЕРИАЛ" : film.mediaKind == .anime ? "АНИМЕ" : "МУЛЬТФИЛЬМ"))").font(.system(size: 9, weight: .semibold)).tracking(1.5).foregroundStyle(Palette.accent) }
                                    Text(film.title).font(.system(size: 30, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                                    if let original = film.alternativeName, !original.isEmpty, original != film.title { Text(original).font(.system(size: 12)).foregroundStyle(Palette.muted) }
                                    Text(film.metadata).font(.system(size: 12)).foregroundStyle(Palette.muted).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                                    HStack(spacing: 8) {
                                        if let kp = film.rating?.kp, kp > 0 { PublicScore(brand: "kinopoisk", score: kp) }
                                        if let imdb = film.rating?.imdb, imdb > 0 { PublicScore(brand: "imdb", score: imdb) }
                                        if let age = film.ageRating { Pill(text: "\(age)+") }
                                    }
                                    if let votes = film.votes?.kp, votes > 0 {
                                        Text("\(votes.formatted(.number.locale(Locale(identifier: "ru_RU")))) оценок на Кинопоиске")
                                            .font(.system(size: 10)).foregroundStyle(Palette.muted)
                                    }
                                    WatchButton { showPlatforms = true }.padding(.top, 3)
                                }.padding(.top, 6)
                            }
                            VStack(alignment: .leading, spacing: 12) {
                                Text("О фильме").font(.system(size: 16, weight: .semibold))
                                if let slogan = film.slogan, !slogan.isEmpty {
                                    Text(slogan).font(.system(size: 12)).italic().foregroundStyle(Palette.accent).textSelection(.enabled)
                                }
                                Text(film.summary).font(.system(size: 13)).lineSpacing(6).foregroundStyle(Palette.text.opacity(0.8)).textSelection(.enabled)
                            }
                            MovieAwardsView(snapshot: awards, isLoading: loadingAwards, error: awardsError,
                                retry: { Task { await refreshAwards(force: true) } },
                                loadMore: { Task { await loadMoreAwards() } })
                            MovieInformationView(movie: film)
                            if loadingDetails { HStack(spacing: 8) { DotSpinner(size: 16); Text("Загружаем детали…").font(.system(size: 11)).foregroundStyle(Palette.muted) } }
                            if let detailsError { Text("Подробности недоступны: \(detailsError)").font(.system(size: 11)).foregroundStyle(Palette.muted) }
                            Link(destination: URL(string: "https://www.kinopoisk.ru/film/\(movie.id)/")!) { Label("Открыть на Кинопоиске", systemImage: "arrow.up.right").font(.system(size: 11)) }.foregroundStyle(Palette.muted)
                        }.padding(28)
                    }.frame(maxWidth: .infinity)
                    Rectangle().fill(Palette.line).frame(width: 1)
                    personalPanel(draft).frame(width: 330).background(Palette.sidebar)
                }
            } else { DotSpinner(size: 38).frame(maxWidth: .infinity, maxHeight: .infinity) }
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack {
                if model.entry(for: movie.id) != nil {
                    Button("Убрать из коллекции") { showDelete = true }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.muted)
                } else { Text("Сохраните фильм, чтобы он появился в коллекции").font(.system(size: 11)).foregroundStyle(Palette.muted) }
                Spacer()
                Button("Отмена", action: requestClose).buttonStyle(AccentButton(secondary: true))
                Button("Сохранить в коллекцию") { save() }.buttonStyle(AccentButton()).disabled(status == nil || draft == nil).opacity(status == nil ? 0.4 : 1)
                    .keyboardShortcut("s", modifiers: .command)
            }.padding(.horizontal, 28).padding(.vertical, 18)
        }.frame(width: 980, height: 740).background(Palette.background).foregroundStyle(Palette.text)
            .interactiveDismissDisabled(dirty)
            .onExitCommand(perform: requestClose)
            .task {
                let entry = model.entry(for: movie.id)
                var initial = entry ?? LibraryEntry(movie: movie, status: .watched, criteria: model.document.defaultCriteria.map { Criterion(name: $0) })
                if entry == nil { initial.watchedAt = nil }
                draft = initial
                status = entry?.status
                if let cached = entry?.movie { fullMovie = cached }
                awards = entry?.movie.awardsSnapshot
                if awards?.movieID != movie.id { awards = nil }
                async let details: Void = refreshDetails()
                async let awardsLoad: Void = refreshAwards()
                _ = await (details, awardsLoad)
            }
            .sheet(isPresented: $showPlatforms) {
                WatchPlatformsView(movie: film, isLoading: loadingDetails, loadFailed: detailsError != nil) {
                    Task { await refreshDetails() }
                }.preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showAdvanced) {
                if let draft {
                    CriteriaEditor(criteria: draft.criteria, saveDefaults: model.saveDefaultCriteria) { values in
                        self.draft?.criteria = values; self.draft?.ratingMode = .advanced
                        if status == nil { status = .watched }; dirty = true
                    }
                }
            }
            .confirmationDialog("Закрыть без сохранения?", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("Закрыть без сохранения", role: .destructive) { dismiss() }
                Button("Продолжить редактирование", role: .cancel) {}
            } message: { Text("Изменения этого фильма ещё не сохранены.") }
            .confirmationDialog("Убрать фильм из коллекции?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Убрать фильм", role: .destructive) { if model.remove(id: movie.id) { dismiss() } }
                Button("Отмена", role: .cancel) {}
            } message: { Text("Оценка, критерии, прогресс и заметка будут удалены.") }
    }
    private func personalPanel(_ entry: LibraryEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                VStack(alignment: .leading, spacing: 13) {
                    Text("МОЯ ИСТОРИЯ").font(.system(size: 9, weight: .semibold)).tracking(1.8).foregroundStyle(Palette.accent)
                    Text(film.supportsEpisodes ? "Статус просмотра" : "Что для вас этот фильм?").font(.system(size: 19, weight: .medium))
                    ForEach(WatchStatus.allCases, id: \.self) { value in
                        Button { status = value; dirty = true } label: {
                            HStack(spacing: 10) { Image(systemName: value.icon); Text(value.title).font(.system(size: 12, weight: .medium)); Spacer(); if status == value { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) } }
                                .foregroundStyle(status == value ? Palette.accent : Palette.muted)
                                .padding(13).background(status == value ? Palette.accent.opacity(0.10) : Palette.surface, in: RoundedRectangle(cornerRadius: 9))
                                .overlay { RoundedRectangle(cornerRadius: 9).stroke(status == value ? Palette.accent.opacity(0.4) : .clear, lineWidth: 1) }
                        }.buttonStyle(.plain)
                    }
                }
                Rectangle().fill(Palette.line).frame(height: 1)
                if film.supportsEpisodes || entry.episodeProgress != nil {
                    EpisodeTracker(seasons: film.seasons, loading: loadingDetails || loadingSeasons,
                        progress: Binding(get: { self.draft?.episodeProgress }, set: { mark in
                            self.draft?.episodeProgress = mark
                            if mark != nil && status == nil { status = .watchlist }
                            dirty = true
                        }))
                    Rectangle().fill(Palette.line).frame(height: 1)
                }
                VStack(alignment: .leading, spacing: 15) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Моя оценка").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text(entry.effectiveRating?.ratingText ?? "—").font(.system(size: 31, weight: .medium, design: .rounded)).foregroundStyle(Palette.accent)
                        Text(entry.isExtraRating ? "ЭКСТРА" : "/ 10").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                    if entry.ratingMode == .simple {
                        ScorePicker(score: Binding(get: { self.draft?.simpleRating }, set: { self.draft?.simpleRating = $0; if status == nil { status = .watched }; dirty = true }))
                        HStack { Text("Не зашло"); Spacer(); Text("В самое сердце") }.font(.system(size: 9)).foregroundStyle(Palette.muted)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Среднее по критериям", systemImage: "slider.horizontal.3").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent)
                            ForEach(entry.criteria.filter { $0.score != nil }) { criterion in
                                HStack { Text(criterion.name).lineLimit(1); Spacer(); Text("\(criterion.score ?? 0)").monospacedDigit() }.font(.system(size: 11)).foregroundStyle(Palette.muted)
                            }
                            Text("Оценено \(entry.ratedCriteriaCount) из \(entry.criteria.count). Пустые критерии не учитываются.").font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
                        }
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Button {
                            self.draft?.simpleRating = entry.isExtraRating ? nil : 11
                            self.draft?.ratingMode = .simple
                            if status == nil { status = .watched }
                            dirty = true
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: "star.circle.fill").font(.system(size: 17))
                                Text("11 · Экстра-оценка").font(.system(size: 12, weight: .semibold))
                                Spacer()
                                if entry.isExtraRating { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                            }.foregroundStyle(entry.isExtraRating ? Color.white : Palette.goldText)
                                .padding(12)
                                .background(entry.isExtraRating ? AnyShapeStyle(Palette.goldGradient) : AnyShapeStyle(Palette.gold.opacity(0.10)), in: RoundedRectangle(cornerRadius: 9))
                                .overlay { RoundedRectangle(cornerRadius: 9).stroke(Palette.gold.opacity(0.7), lineWidth: 1) }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("11 · Экстра-оценка")
                            .accessibilityAddTraits(entry.isExtraRating ? .isSelected : [])
                        Text("Для особенных фильмов. В статистике считается как 10 баллов.")
                            .font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
                    }
                    Button { showAdvanced = true } label: {
                        HStack { Image(systemName: "slider.horizontal.3"); Text(entry.ratingMode == .advanced ? "Изменить критерии" : "Расширенная оценка"); Spacer(); Image(systemName: "arrow.up.right").font(.system(size: 10)) }.font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent)
                            .padding(12).overlay { RoundedRectangle(cornerRadius: 9).stroke(Palette.accent.opacity(0.25), lineWidth: 1) }
                    }.buttonStyle(.plain)
                    HStack {
                        if entry.ratingMode == .advanced {
                            Button("Обычная оценка") { self.draft?.ratingMode = .simple; dirty = true }
                        }
                        Spacer()
                        if entry.effectiveRating != nil {
                            Button("Сбросить") {
                                if entry.ratingMode == .simple { self.draft?.simpleRating = nil }
                                else { self.draft?.criteria = entry.criteria.map { Criterion(id: $0.id, name: $0.name) } }
                                dirty = true
                            }
                        }
                    }.buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                Rectangle().fill(Palette.line).frame(height: 1)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Послевкусие").font(.system(size: 14, weight: .semibold))
                    Text("Пара слов, чтобы вспомнить ощущение.").font(.system(size: 10)).foregroundStyle(Palette.muted)
                    TextEditor(text: Binding(get: { self.draft?.notes ?? "" }, set: { self.draft?.notes = $0; dirty = true }))
                        .font(.system(size: 12)).scrollContentBackground(.hidden).padding(8).frame(height: 100)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8)).accessibilityLabel("Личная заметка")
                }
                if status == .watched, let date = entry.watchedAt { Text("Просмотрен \(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ru_RU"))))").font(.system(size: 10)).foregroundStyle(Palette.muted) }
            }.padding(24)
        }
    }
    private func refreshDetails() async {
        loadingDetails = true
        detailsError = nil
        do {
            var updated = try await model.details(for: movie)
            try Task.checkCancellation()
            if updated.seasons.isEmpty { updated.seasonsInfo = film.seasonsInfo }
            fullMovie = updated
            if (awards?.items.isEmpty ?? true), let items = updated.awards, !items.isEmpty {
                awards = MovieAwardsSnapshot(movieID: movie.id, items: items, fetchedAt: .distantPast, fromMovieCard: true)
            }
        } catch {
            if !Task.isCancelled { detailsError = AppModel.message(error) }
        }
        loadingDetails = false
        guard !Task.isCancelled, film.supportsEpisodes,
              film.seasons.isEmpty || film.seasons.contains(where: { $0.count == nil }) else { return }
        loadingSeasons = true
        defer { loadingSeasons = false }
        if let seasons = try? await model.seasons(for: movie.id), !Task.isCancelled, !seasons.isEmpty {
            var updated = film
            updated.seasonsInfo = Season.normalized((film.seasonsInfo ?? []) + seasons).map {
                SeasonInfo(number: $0.id, episodesCount: $0.count)
            }
            fullMovie = updated
        }
    }
    private func refreshAwards(force: Bool = false) async {
        guard !loadingAwards else { return }
        loadingAwards = true; awardsError = nil
        if awards == nil, let cached = await model.cachedAwards(for: movie.id) { awards = cached }
        do {
            let updated = try await model.awards(for: movie.id, force: force)
            try Task.checkCancellation()
            if updated.items.isEmpty, let items = film.awards, !items.isEmpty {
                awards = MovieAwardsSnapshot(movieID: movie.id, items: items, fetchedAt: .distantPast, fromMovieCard: true)
            } else { awards = updated }
        } catch { if !Task.isCancelled { awardsError = "Не удалось обновить награды. \(AppModel.message(error))" } }
        loadingAwards = false
    }
    private func loadMoreAwards() async {
        guard !loadingAwards, let snapshot = awards, snapshot.hasNext else { return }
        loadingAwards = true; awardsError = nil
        do {
            let updated = try await model.moreAwards(snapshot)
            try Task.checkCancellation()
            awards = updated
        } catch { if !Task.isCancelled { awardsError = "Не удалось загрузить следующую страницу. \(AppModel.message(error))" } }
        loadingAwards = false
    }
    private func requestClose() { if dirty { showDiscard = true } else { dismiss() } }
    private func save() {
        guard var entry = draft, let status else { return }
        entry.movie = film; entry.movie.awardsSnapshot = awards; entry.status = status
        if model.save(entry) { model.notice = "«\(film.title)» сохранён в коллекции"; dirty = false; dismiss() }
    }
}

struct ScorePicker: View {
    @Binding var score: Int?
    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...10, id: \.self) { value in
                Button { score = score == value ? nil : value } label: {
                    Text("\(value)").font(.system(size: 10, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity).frame(height: 29)
                        .foregroundStyle(score == value ? Palette.background : Palette.muted)
                        .background(score == value ? Palette.accent : Palette.elevated, in: RoundedRectangle(cornerRadius: 5))
                }.buttonStyle(.plain).accessibilityLabel("Оценка \(value) из 10").accessibilityAddTraits(score == value ? .isSelected : [])
            }
        }
    }
}

struct CriteriaEditor: View {
    @Environment(\.dismiss) var dismiss
    @State var criteria: [Criterion]
    let saveDefaults: ([String]) -> Void
    let apply: ([Criterion]) -> Void
    @State private var newName = ""
    @State private var defaultsSaved = false
    private var trimmed: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { criteria.contains { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame } }
    private var valid: Bool { !trimmed.isEmpty && trimmed.count <= 60 && !duplicate && criteria.count < 30 }
    private var average: Double? {
        let values = criteria.compactMap(\.score)
        return values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Разобрать по кадрам").font(.system(size: 29, weight: .medium))
                Text("Оцените то, что важно вам. Итог — среднее заполненных критериев.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                HStack(alignment: .firstTextBaseline) {
                    Text(average?.ratingText ?? "—").font(.system(size: 40, weight: .medium, design: .rounded)).foregroundStyle(Palette.accent)
                    Text("/ 10").font(.system(size: 12)).foregroundStyle(Palette.muted)
                    Spacer()
                    Text("\(criteria.compactMap(\.score).count) из \(criteria.count) оценено").font(.system(size: 11)).foregroundStyle(Palette.muted)
                }.padding(.top, 6)
            }.padding(28)
            Rectangle().fill(Palette.line).frame(height: 1)
            ScrollView {
                VStack(spacing: 20) {
                    ForEach($criteria) { $criterion in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(criterion.name).font(.system(size: 13, weight: .medium))
                                Spacer()
                                if criterion.score != nil { Button("Сбросить") { criterion.score = nil }.buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(Palette.muted) }
                                Button { criteria.removeAll { $0.id == criterion.id }; defaultsSaved = false } label: { Image(systemName: "minus.circle").foregroundStyle(Palette.muted) }.buttonStyle(.plain).help("Удалить критерий «\(criterion.name)»")
                            }
                            ScorePicker(score: $criterion.score)
                        }
                    }
                    if criteria.isEmpty { Text("Добавьте первый критерий ниже").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.vertical, 20) }
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 10) {
                            TextField("Свой критерий, например «Атмосфера»", text: $newName).textFieldStyle(.plain).font(.system(size: 12)).padding(12).background(Palette.surface, in: RoundedRectangle(cornerRadius: 8)).onSubmit(add)
                            Button(action: add) { Image(systemName: "plus").font(.system(size: 13, weight: .medium)).frame(width: 38, height: 38).background(Palette.elevated, in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain).disabled(!valid).help("Добавить критерий")
                        }
                        if duplicate { Text("Такой критерий уже есть").font(.system(size: 10)).foregroundStyle(.orange) }
                        if trimmed.count > 60 { Text("До 60 символов").font(.system(size: 10)).foregroundStyle(.orange) }
                    }
                    Button {
                        saveDefaults(criteria.map(\.name)); defaultsSaved = true
                    } label: { Label(defaultsSaved ? "Набор сохранён" : "Использовать этот набор для новых фильмов", systemImage: defaultsSaved ? "checkmark" : "square.stack") }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.muted).disabled(criteria.isEmpty)
                }.padding(28)
            }
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack {
                Text("Нажмите оценку повторно, чтобы убрать её.").font(.system(size: 10)).foregroundStyle(Palette.muted)
                Spacer()
                Button("Отмена") { dismiss() }.buttonStyle(AccentButton(secondary: true))
                Button("Применить") { apply(criteria); dismiss() }.buttonStyle(AccentButton())
            }.padding(22)
        }.frame(width: 620, height: 700).background(Palette.background).foregroundStyle(Palette.text)
    }
    private func add() {
        guard valid else { return }
        criteria.append(Criterion(name: trimmed)); newName = ""; defaultsSaved = false
    }
}
