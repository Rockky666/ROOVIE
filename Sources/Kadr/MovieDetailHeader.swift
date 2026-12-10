import SwiftUI
import FilmCore

struct MovieDetailHeader: View {
    let movie: Movie
    let watch: () -> Void

    private var kind: String {
        switch movie.mediaKind {
        case .series: return "СЕРИАЛ"
        case .anime: return "АНИМЕ"
        case .cartoon: return "МУЛЬТФИЛЬМ"
        default: return "ФИЛЬМ"
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 24) {
            PosterView(url: movie.posterURL, title: movie.title)
                .frame(width: 240, height: 360).clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 13) {
                Text([movie.year.map(String.init), kind].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 9, weight: .semibold)).tracking(1.5).foregroundStyle(Palette.accent)
                Text(movie.title).font(.system(size: 30, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                if let original = movie.alternativeName, !original.isEmpty, original != movie.title {
                    Text(original).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Text(movie.metadata).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                MovieRatingsView(movie: movie)
                VStack(alignment: .leading, spacing: 15) {
                    credit("Режиссёр", role: "director")
                    credit("Продюсеры", role: "producer")
                    credit("Сценарий", role: "writer")
                }.padding(.top, 3)
                Spacer(minLength: 12)
                ViewingActions(trailerURL: movie.videos?.trailers?.compactMap(\.destinationURL).first, watch: watch)
            }.padding(.top, 6).frame(maxWidth: .infinity, minHeight: 360, alignment: .leading)
        }
    }

    private func credit(_ title: String, role: String) -> some View {
        var seen = Set<String>()
        let names = (movie.persons ?? []).filter { $0.enProfession == role }
            .map(\.displayName).filter { $0 != "Имя не указано" && seen.insert($0).inserted }
        let text = names.isEmpty ? "Нет данных" : names.joined(separator: ", ")
        return HStack(alignment: .top, spacing: 12) {
            Text(title).foregroundStyle(Palette.muted).frame(width: 80, alignment: .leading)
            Text(text).foregroundStyle(Palette.text.opacity(0.9)).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).help(text)
        }.font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
    }
}
