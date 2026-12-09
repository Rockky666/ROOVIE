import SwiftUI
import FilmCore

struct MarathonView: View {
    @EnvironmentObject var model: AppModel
    var topInset: CGFloat = 0
    @State private var selectedID: String?
    @State private var showsCustom = false
    @State private var query = ""
    @State private var confirmsDelete = false
    private let columns = [GridItem(.adaptive(minimum: 290, maximum: 450), spacing: 22)]
    private var selected: MovieMarathon? { model.allMarathons.first { $0.id == selectedID } }
    private var values: [MovieMarathon] {
        (showsCustom ? model.customMarathons.marathons : model.franchiseMarathons).filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
        }
    }
    var body: some View {
        ScrollView {
            Group {
                if let selected { detail(selected) } else { catalog }
            }.padding(.top, topInset)
        }.scrollIndicators(.hidden)
            .confirmationDialog("Удалить свою подборку? Фильмы останутся в коллекции.", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Удалить подборку", role: .destructive) {
                    if let id = selectedID, model.deleteMarathon(id: id) { selectedID = nil }
                }
                Button("Отмена", role: .cancel) {}
            }
    }
    private var catalog: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Марафоны").font(.system(size: 28, weight: .bold))
                    Text("Знакомые вселенные. Правильный порядок. Ваш следующий киновечер.")
                        .font(.system(size: 13)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Button { newMarathon() } label: { Label("Своя подборка", systemImage: "plus") }.buttonStyle(AccentButton())
            }
            HStack(spacing: 18) {
                HStack(spacing: 3) {
                    tab("Франшизы", count: model.franchiseMarathons.count, custom: false)
                    tab("Мои подборки", count: model.customMarathons.marathons.count, custom: true)
                }.padding(4).background(Palette.surface, in: Capsule())
                Spacer()
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                    TextField("Найти подборку", text: $query).textFieldStyle(.plain)
                }.font(.system(size: 12)).padding(11).frame(width: 240).background(Palette.surface, in: RoundedRectangle(cornerRadius: 9))
            }
            if values.isEmpty {
                EmptyState(icon: showsCustom ? "square.stack" : "magnifyingglass", title: query.isEmpty ? "История по вашим правилам" : "Подборки не найдены", description: query.isEmpty ? "Создайте свою подборку или сохраните копию готовой и измените порядок фильмов." : "Попробуйте другое название.")
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                    ForEach(values) { value in
                        MarathonCard(marathon: value, watched: value.watchedCount(in: model.entries), average: value.averageRating(in: model.entries)) { selectedID = value.id }
                    }
                }
            }
        }.padding(.horizontal, 38).padding(.top, 20).padding(.bottom, 40)
    }
    private func tab(_ title: String, count: Int, custom: Bool) -> some View {
        Button { showsCustom = custom; query = "" } label: {
            HStack(spacing: 7) { Text(title); Text("\(count)").foregroundStyle(Palette.muted) }
                .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 15).frame(height: 32)
                .background(showsCustom == custom ? Palette.elevated : .clear, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(showsCustom == custom ? .isSelected : [])
    }
    private func detail(_ value: MovieMarathon) -> some View {
        let custom = model.customMarathons.marathons.contains { $0.id == value.id }
        let watched = value.watchedCount(in: model.entries)
        return VStack(alignment: .leading, spacing: 24) {
            Button { selectedID = nil } label: { Label("Все подборки", systemImage: "arrow.left") }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Palette.muted)
            HStack(alignment: .top, spacing: 30) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(value.name).font(.system(size: 32, weight: .bold))
                    Text(value.summary).font(.system(size: 13)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 16) {
                        Label(filmCountText(value.movies.count), systemImage: "film")
                        Label(value.durationLabel, systemImage: "clock")
                            .help(value.unknownDurationCount > 0 ? "Длительность не указана у \(value.unknownDurationCount) фильмов" : "Общая длительность фильмов")
                        Label("\(watched) из \(value.movies.count) просмотрено", systemImage: "checkmark.circle")
                        Label(value.averageRating(in: model.entries).map { "\($0.ratingText) · ср. оценка" } ?? "Нет моей оценки", systemImage: "star.fill")
                            .help("Средняя личная оценка просмотренных частей. Без оценки не учитываются; 11 считается как 10.")
                    }.font(.system(size: 12)).foregroundStyle(Palette.accent)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 12) {
                    Button { model.marathonDraft = custom ? value : value.editableCopy() } label: {
                        Label(custom ? "Изменить подборку" : "Создать свою копию", systemImage: custom ? "pencil" : "square.on.square")
                    }.buttonStyle(AccentButton(secondary: true))
                    if custom { Button("Удалить подборку") { confirmsDelete = true }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.muted) }
                }
            }
            MarathonProgress(watched: watched, total: value.movies.count)
                .accessibilityElement().accessibilityLabel("Прогресс марафона").accessibilityValue("\(watched) из \(value.movies.count)")
            if !custom { Label("По хронологии основных событий · полнометражные фильмы", systemImage: "arrow.triangle.branch").font(.system(size: 11)).foregroundStyle(Palette.muted) }
            ForEach(value.groups) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.title).font(.system(size: 18, weight: .semibold))
                    if let note = group.note { Text(note).font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                    LazyVStack(spacing: 8) {
                        ForEach(group.movies) { movie in
                            movieRow(movie, index: (value.movies.firstIndex { $0.id == movie.id } ?? 0) + 1)
                        }
                    }
                }
            }
            if !value.sources.isEmpty {
                HStack(spacing: 14) {
                    Text("О порядке:").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    ForEach(value.sources, id: \.url) { source in Link(source.title, destination: source.url).font(.system(size: 11)).foregroundStyle(Palette.muted) }
                }.padding(.top, 8)
            }
        }.padding(.horizontal, 38).padding(.top, 20).padding(.bottom, 40)
    }
    private func movieRow(_ movie: Movie, index: Int) -> some View {
        let watched = model.entry(for: movie.id)?.status == .watched
        return HStack(spacing: 16) {
            Text(String(format: "%02d", index)).font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.muted).frame(width: 30)
            Button { model.selectedMovie = model.entry(for: movie.id)?.movie ?? movie } label: {
                HStack(spacing: 15) {
                    PosterView(url: movie.thumbnailURL, title: movie.title).frame(width: 48, height: 72).clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(movie.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text)
                        Text(movie.metadata).font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("Открыть фильм и поставить оценку")
            if let rating = model.entry(for: movie.id)?.effectiveRating {
                Text(rating.ratingText).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).padding(8)
                    .background(Palette.ratingBackground(rating), in: RoundedRectangle(cornerRadius: 6))
            }
            Button { model.toggleMarathonWatched(movie) } label: {
                Image(systemName: watched ? "checkmark.circle.fill" : "circle").font(.system(size: 23)).foregroundStyle(watched ? Palette.accent : Palette.muted)
                    .frame(width: 42, height: 42).contentShape(Rectangle())
            }.buttonStyle(.plain).help(watched ? "Перенести в «Смотреть позже»" : "Отметить просмотренным")
                .accessibilityLabel("\(movie.title): \(watched ? "просмотрен" : "отметить просмотренным")")
        }.padding(12).background(Palette.surface, in: RoundedRectangle(cornerRadius: 11))
    }
    private func newMarathon() {
        model.marathonDraft = MovieMarathon(name: "", groups: [MarathonGroup(title: "Мой порядок просмотра", movies: [])])
    }
}

private struct MarathonCard: View {
    let marathon: MovieMarathon
    let watched: Int
    let average: Double?
    let action: () -> Void
    @State private var hovered = false
    private var covers: [Movie] {
        let values = marathon.movies
        guard values.count > 3 else { return values }
        return [values[0], values[values.count / 2], values[values.count - 1]]
    }
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                GeometryReader { geometry in
                    ZStack {
                        LinearGradient(colors: [Palette.elevated, Palette.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
                        ForEach(Array(covers.enumerated()), id: \.element.id) { index, movie in
                            let position = Double(index) - Double(covers.count - 1) / 2
                            PosterView(url: movie.thumbnailURL, title: movie.title).frame(width: 108, height: 162)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                                .rotationEffect(.degrees(position * 9))
                                .offset(x: CGFloat(position) * min(82, geometry.size.width / 4), y: index == covers.count / 2 ? -2 : 12)
                                .zIndex(index == covers.count / 2 ? 2 : 1)
                        }
                    }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }.frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 11))
                HStack(alignment: .top) {
                    Text(marathon.name).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 3)
                }
                HStack(spacing: 8) {
                    Text("\(filmCountText(marathon.movies.count)) · \(marathon.durationLabel)").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    Spacer(minLength: 0)
                    Label(average?.ratingText ?? "—", systemImage: "star.fill")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Palette.ratingBackground(average), in: Capsule())
                        .help("Моя средняя оценка просмотренных частей. 11 учитывается как 10.")
                }
                HStack(spacing: 9) {
                    MarathonProgress(watched: watched, total: marathon.movies.count).accessibilityHidden(true)
                    Text("\(watched)/\(marathon.movies.count)").font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Palette.muted)
                }
            }.foregroundStyle(Palette.text).padding(14).background(Palette.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(hovered ? Palette.accent.opacity(0.55) : Palette.line, lineWidth: 1) }
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).onHover { hovered = $0 }.animation(.easeInOut(duration: 0.15), value: hovered)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(marathon.name), \(filmCountText(marathon.movies.count)), просмотрено \(watched), моя средняя оценка \(average?.ratingText ?? "не выставлена"). Открыть подборку")
    }
}

private struct MarathonProgress: View {
    let watched: Int
    let total: Int
    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(Palette.line).overlay(alignment: .leading) {
                Capsule().fill(Palette.accent).frame(width: geometry.size.width * min(1, max(0, Double(watched) / Double(max(1, total)))))
            }
        }.frame(height: 4)
    }
}

func filmCountText(_ count: Int) -> String {
    let last = count % 10, lastTwo = count % 100
    let word = (11...14).contains(lastTwo) ? "фильмов" : last == 1 ? "фильм" : (2...4).contains(last) ? "фильма" : "фильмов"
    return "\(count) \(word)"
}
