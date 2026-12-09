import SwiftUI
import FilmCore

private struct BrandLogo: View {
    let name: String
    var body: some View {
        if let url = Bundle.module.url(forResource: name, withExtension: name == "imdb" ? "svg" : "png", subdirectory: "BrandLogos"),
           let image = NSImage(contentsOf: url) {
            Image(nsImage: image).renderingMode(.original).resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}

struct MovieViewingControls: View {
    let movie: Movie
    let watch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 8) {
                    let hasKP = (movie.rating?.kp ?? 0) > 0
                    if let kp = movie.rating?.kp, hasKP {
                        PublicScore(brand: "kinopoisk", score: kp)
                    }
                    if let imdb = movie.rating?.imdb, imdb > 0 {
                        PublicScore(brand: "imdb", score: imdb)
                            .padding(.leading, hasKP ? 10 : 0)
                    }
                    if let age = movie.ageRating { Pill(text: "\(age)+") }
                }
                if let votes = movie.votes?.kp, votes > 0 {
                    Text("\(votes.formatted(.number.locale(Locale(identifier: "ru_RU")))) оценок на Кинопоиске")
                        .font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
            }
            ViewingActions(watch: watch)
        }
    }
}

private struct PublicScore: View {
    let brand: String
    let score: Double
    var body: some View {
        HStack(spacing: 7) {
            if brand == "imdb" {
                BrandLogo(name: brand).frame(width: 44, height: 22)
            } else {
                BrandLogo(name: brand).frame(width: 26, height: 26)
                    .background(.black, in: RoundedRectangle(cornerRadius: 5))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            Text(score.ratingText).font(.system(size: 14, weight: .semibold)).monospacedDigit()
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("\(brand == "imdb" ? "IMDb" : "Кинопоиск") \(score.ratingText)")
    }
}

private struct ViewingActions: View {
    let watch: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 13) {
            Button(action: watch) {
                HStack(spacing: 13) {
                    Image(systemName: "play.fill").font(.system(size: 15))
                    Text("Смотреть")
                }.frame(width: 180, height: 50)
                    .background(LinearGradient(colors: [Color(red: 0.1, green: 0.48, blue: 0),
                        Color(red: 0.26, green: 0.88, blue: 0.04)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                    .brightness(hovered ? 0.06 : 0).contentShape(Capsule())
            }.onHover { hovered = $0 }

            Button(action: {}) {
                Text("Трейлер").frame(width: 136, height: 50)
                    .background(LinearGradient(colors: [Color(white: 0.21), Color(red: 0.10, green: 0.115, blue: 0.095)],
                        startPoint: .leading, endPoint: .trailing), in: Capsule())
            }.buttonStyle(TrailerPlaceholderStyle()).disabled(true)
        }.buttonStyle(.plain).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
    }
}

private struct TrailerPlaceholderStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

struct WatchPlatformsView: View {
    @Environment(\.dismiss) private var dismiss
    let movie: Movie
    let isLoading: Bool
    let loadFailed: Bool
    let retry: () -> Void
    private var platforms: [WatchPlatform] {
        movie.watchPlatforms.filter { $0.destinationURL?.host?.lowercased() != "kinopub.my" }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Где смотреть").font(.system(size: 22, weight: .semibold))
                Spacer()
                if isLoading { DotSpinner(size: 16) }
                Button { dismiss() } label: {
                    Image(systemName: "xmark").frame(width: 28, height: 28).background(Palette.elevated, in: Circle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Закрыть")
            }
            Text(movie.title).font(.system(size: 14)).foregroundStyle(Palette.muted).lineLimit(2)
            ScrollView {
                VStack(spacing: 8) {
                    Link(destination: movie.kinoPubSearchURL) {
                        row("KinoPub", subtitle: "Поиск по названию") {
                            BrandLogo(name: "kinopub").frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }.buttonStyle(PlatformLinkStyle())
                    ForEach(platforms) { platform in
                        if let url = platform.destinationURL {
                            Link(destination: url) {
                                row(platform.displayName) { PlatformLogo(platform: platform) }
                            }.buttonStyle(PlatformLinkStyle())
                        }
                    }
                }.padding(1)
            }.frame(height: min(312, CGFloat(platforms.count + 1) * 64 - 6))
            if loadFailed {
                HStack {
                    Text("Список площадок не обновился.").foregroundStyle(Palette.muted)
                    Button("Повторить", action: retry).buttonStyle(.plain).foregroundStyle(Palette.accent)
                }.font(.system(size: 12))
            }
            Text("Ссылки откроются в браузере. Доступность зависит от региона и подписки.")
                .font(.system(size: 11)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(24).frame(width: 412).background(Palette.background).foregroundStyle(Palette.text)
    }

    private func row<Logo: View>(_ name: String, subtitle: String? = nil, @ViewBuilder logo: () -> Logo) -> some View {
        HStack(spacing: 12) {
            logo()
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(Palette.muted) }
            }
            Spacer()
            Image(systemName: "arrow.up.right").foregroundStyle(Palette.muted)
        }.padding(.horizontal, 14).frame(height: 56).foregroundStyle(Palette.text)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle())
    }
}

private struct PlatformLogo: View {
    let platform: WatchPlatform
    @State private var poster: CachedPoster?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7).fill(Palette.elevated)
            if let original = PlatformBranding.image(for: platform) {
                Image(nsImage: original).renderingMode(.original).resizable().scaledToFit()
            } else if let poster {
                Image(decorative: poster.image, scale: 1).renderingMode(.original).resizable().scaledToFit().padding(4)
            } else {
                Image(systemName: "play.tv").font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
        }.frame(width: 28, height: 28).clipShape(RoundedRectangle(cornerRadius: 7)).accessibilityHidden(true)
            .task(id: platform.logoURL) {
                guard PlatformBranding.image(for: platform) == nil else { poster = nil; return }
                guard let url = platform.logoURL else { poster = nil; return }
                poster = PosterCache.shared.memoryImage(for: url)
                do {
                    let loaded = try await PosterCache.shared.image(for: url)
                    guard !Task.isCancelled else { return }
                    poster = loaded
                } catch { /* A missing logo never disables the platform link. */ }
            }
    }
}

private enum PlatformBranding {
    private static let icons: [String: NSImage] = {
        var images: [String: NSImage] = [:]
        for name in ["start", "premier", "ivi", "okko", "kinopoisk"] {
            for ext in ["png", "ico"] {
                if let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "PlatformLogos"),
                   let image = NSImage(contentsOf: url) {
                    images[name] = image
                    break
                }
            }
        }
        return images
    }()
    static func image(for platform: WatchPlatform) -> NSImage? {
        let host = platform.destinationURL?.host?.lowercased() ?? ""
        for (domain, name) in [("start.ru", "start"), ("premier.one", "premier"), ("ivi.ru", "ivi"),
                               ("okko.tv", "okko"), ("kinopoisk.ru", "kinopoisk")] {
            if host == domain || host.hasSuffix("." + domain) { return icons[name] }
        }
        let name = platform.displayName.lowercased().replacingOccurrences(of: " ", with: "")
        switch name {
        case "start": return icons["start"]
        case "premier": return icons["premier"]
        case "ivi", "иви": return icons["ivi"]
        case "okko": return icons["okko"]
        case "kinopoisk", "kinopoiskhd", "кинопоиск", "кинопоискhd": return icons["kinopoisk"]
        default: return nil
        }
    }
}

private struct PlatformLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoveredPlatformLink(configuration: configuration)
    }
    private struct HoveredPlatformLink: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovered = false
        var body: some View {
            configuration.label
                .overlay { RoundedRectangle(cornerRadius: 9).stroke(hovered ? Palette.accent.opacity(0.5) : Palette.line, lineWidth: 1) }
                .opacity(configuration.isPressed ? 0.75 : 1)
                .onHover { hovered = $0 }
                .animation(.easeInOut(duration: 0.14), value: hovered)
        }
    }
}
