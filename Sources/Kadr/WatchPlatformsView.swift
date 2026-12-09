import SwiftUI
import FilmCore

struct WatchPlatformsView: View {
    let platforms: [WatchPlatform]
    let isLoading: Bool
    let loadFailed: Bool
    let retry: () -> Void
    @State private var expanded = false
    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.tv").font(.system(size: 16)).foregroundStyle(Palette.accent)
                Text("Где посмотреть").font(.system(size: 13, weight: .semibold))
                Spacer()
                if isLoading { ProgressView().controlSize(.mini) }
                if !platforms.isEmpty {
                    Text("\(platforms.count)").font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.muted).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Palette.elevated, in: Capsule())
                } else if !isLoading {
                    if loadFailed {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(Palette.accent)
                    } else {
                        Text("Нет данных").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                }
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Palette.muted).rotationEffect(.degrees(expanded ? 180 : 0))
            }.foregroundStyle(Palette.text).padding(.horizontal, 14).frame(height: 44)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }.buttonStyle(PlatformLinkStyle())
            .disabled(isLoading && platforms.isEmpty)
            .accessibilityLabel("Где посмотреть. Платформ: \(platforms.count)")
            .help("Показать онлайн-кинотеатры")
            .animation(.easeInOut(duration: 0.14), value: expanded)
            .popover(isPresented: $expanded, arrowEdge: .bottom) {
                WatchPlatformsMenu(platforms: platforms, isLoading: isLoading, loadFailed: loadFailed, retry: retry)
                    .preferredColorScheme(.dark)
            }
    }
}

struct WatchPlatformsMenu: View {
    let platforms: [WatchPlatform]
    let isLoading: Bool
    let loadFailed: Bool
    let retry: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Онлайн-кинотеатры").font(.system(size: 12, weight: .semibold))
                Spacer()
                if isLoading { ProgressView().controlSize(.mini) }
            }
            if !platforms.isEmpty {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(platforms) { platform in
                            if let url = platform.destinationURL {
                                Link(destination: url) {
                                    HStack(spacing: 10) {
                                        PlatformLogo(platform: platform)
                                        Text(platform.displayName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(Palette.muted)
                                    }.foregroundStyle(Palette.text).padding(.horizontal, 10).frame(height: 40)
                                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9))
                                        .contentShape(Rectangle())
                                }.buttonStyle(PlatformLinkStyle())
                                    .help("Открыть фильм на \(platform.displayName)")
                            }
                        }
                    }.padding(1)
                }.scrollIndicators(.hidden)
                    .frame(height: min(CGFloat(platforms.count) * 44 - 2, 306))
                Text("По данным ПоискКино. Доступность зависит от региона и подписки.")
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
                if loadFailed { failureRow("Не удалось обновить сохранённые сведения.") }
            } else if isLoading {
                Text("Загружаем платформы…").font(.system(size: 12)).foregroundStyle(Palette.muted)
            } else if loadFailed {
                failureRow("Не удалось загрузить список платформ.")
            } else {
                Text("ПоискКино пока не указал платформы для этого фильма.")
                    .font(.system(size: 12)).foregroundStyle(Palette.muted).lineSpacing(4)
            }
        }.padding(12).frame(width: 280).background(Palette.sidebar).foregroundStyle(Palette.text)
    }
    private func failureRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(message).font(.system(size: 11)).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Повторить", action: retry).buttonStyle(.plain).font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.accent).disabled(isLoading)
        }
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
