import SwiftUI
import FilmCore

struct MovieInformationView: View {
    let movie: Movie
    @State private var showAllActors = false
    private let columns = [GridItem(.adaptive(minimum: 165), spacing: 12, alignment: .top)]
    private var actors: [Person] { movie.persons?.filter { $0.enProfession == "actor" && $0.displayName != "Имя не указано" } ?? [] }
    private var rows: [(String, String)] {
        var values: [(String, String?)] = [
            ("Жанры", movie.genres?.map(\.name).joined(separator: ", ")),
            ("Страны", movie.countries?.map(\.name).joined(separator: ", ")),
            ("Продолжительность", movie.movieLength.flatMap { $0 > 0 ? "\($0) мин" : nil }),
            ("Возраст", movie.ageRating.map { "\($0)+" }),
            ("Рейтинг MPAA", movie.ratingMpaa?.uppercased()),
            ("Премьера в мире", MoviePremiere.displayDate(movie.premiere?.world)),
            ("Премьера в России", MoviePremiere.displayDate(movie.premiere?.russia)),
            ("Цифровой релиз", MoviePremiere.displayDate(movie.premiere?.digital)),
            ("Бюджет", movie.budget?.formatted),
            ("Сборы в мире", movie.fees?.world?.formatted),
            ("Сборы в США", movie.fees?.usa?.formatted),
            ("Сборы в России", movie.fees?.russia?.formatted)
        ]
        if let position = movie.top250, position > 0 { values.append(("Топ-250 Кинопоиска", "№ \(position)")) }
        return values.compactMap { label, value in
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return (label, value)
        }
    }
    private var creators: [(String, String)] {
        [("director", "Режиссёр"), ("writer", "Сценарий"), ("producer", "Продюсеры"),
         ("composer", "Музыка"), ("operator", "Оператор"), ("design", "Художники"),
         ("editor", "Монтаж"), ("voiceover", "Дубляж")].compactMap { role, label in
            var seen = Set<String>()
            let names = (movie.persons ?? []).filter { $0.enProfession == role }
                .map(\.displayName).filter { $0 != "Имя не указано" && seen.insert($0).inserted }
            return names.isEmpty ? nil : (label, names.joined(separator: ", "))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Подробности").font(.system(size: 16, weight: .semibold))
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .top, spacing: 16) {
                            Text(row.0).foregroundStyle(Palette.muted).frame(width: 142, alignment: .leading)
                            Text(row.1).foregroundStyle(Palette.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                        }.font(.system(size: 12)).lineSpacing(3)
                    }
                }
            }
            if !creators.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Создатели").font(.system(size: 16, weight: .semibold))
                    ForEach(Array(creators.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .top, spacing: 16) {
                            Text(row.0).foregroundStyle(Palette.muted).frame(width: 100, alignment: .leading)
                            Text(row.1).foregroundStyle(Palette.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                        }.font(.system(size: 12)).lineSpacing(4)
                    }
                }
            }
            if !actors.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { Text("В ролях").font(.system(size: 16, weight: .semibold)); Text("\(actors.count)").font(.system(size: 11)).foregroundStyle(Palette.muted) }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(Array((showAllActors ? actors : Array(actors.prefix(6))).enumerated()), id: \.offset) { _, person in
                            HStack(alignment: .top, spacing: 9) {
                                CachedArtworkView(url: WatchPlatform(url: person.photo).destinationURL, symbol: "person.fill", fill: true)
                                    .frame(width: 42, height: 56).clipShape(RoundedRectangle(cornerRadius: 6))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(person.displayName).font(.system(size: 11, weight: .medium)).lineLimit(3)
                                    if let role = person.description, !role.isEmpty { Text(role).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(2) }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    if actors.count > 6 {
                        Button(showAllActors ? "Свернуть актёрский состав" : "Показать всех (\(actors.count))") { showAllActors.toggle() }
                            .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent)
                    }
                }
            }
            let trailers = (movie.videos?.trailers ?? []).filter { $0.destinationURL != nil }
            if !trailers.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Трейлеры").font(.system(size: 16, weight: .semibold))
                    ForEach(Array(trailers.prefix(2).enumerated()), id: \.offset) { _, trailer in
                        if let url = trailer.destinationURL {
                            Link(destination: url) {
                                HStack { Image(systemName: "play.rectangle"); Text(trailer.name?.isEmpty == false ? trailer.name! : "Смотреть трейлер").lineLimit(2); Spacer(); Image(systemName: "arrow.up.right").font(.system(size: 10)) }
                                    .font(.system(size: 12)).foregroundStyle(Palette.accent).padding(12)
                                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

struct CachedArtworkView: View {
    let url: URL?
    let symbol: String
    var fill = false
    @State private var poster: CachedPoster?
    init(url: URL?, symbol: String, fill: Bool = false) {
        self.url = url; self.symbol = symbol; self.fill = fill
        _poster = State(initialValue: url.flatMap { PosterCache.shared.memoryImage(for: $0) })
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Palette.elevated
                if let poster {
                    Image(decorative: poster.image, scale: 1).renderingMode(.original).resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else { Image(systemName: symbol).font(.system(size: 20, weight: .light)).foregroundStyle(Palette.muted) }
            }
        }.accessibilityHidden(true).task(id: url) {
            poster = url.flatMap { PosterCache.shared.memoryImage(for: $0) }
            guard let url else { return }
            do {
                let loaded = try await PosterCache.shared.image(for: url)
                guard !Task.isCancelled else { return }
                poster = loaded
            } catch { /* Missing artwork does not hide the accompanying information. */ }
        }
    }
}
