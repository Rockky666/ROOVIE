import SwiftUI
import FilmCore

struct MovieAwardsView: View {
    let snapshot: MovieAwardsSnapshot?
    let isLoading: Bool
    let error: String?
    let retry: () -> Void
    let loadMore: () -> Void
    @State private var filter: AwardFilter = .all
    @State private var expanded = Set<String>()
    private enum AwardFilter: String, CaseIterable { case all = "Все", wins = "Победы", nominations = "Номинации" }
    private var groups: [MovieAwardGroup] {
        guard var snapshot else { return [] }
        if filter == .wins { snapshot.items = snapshot.items.filter { $0.winning == true } }
        if filter == .nominations { snapshot.items = snapshot.items.filter { $0.winning == false } }
        return snapshot.groups
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Награды и номинации").font(.system(size: 18, weight: .semibold))
                Spacer()
                if isLoading { ProgressView().controlSize(.mini) }
                Button(action: retry) { Image(systemName: "arrow.clockwise").font(.system(size: 12)) }
                    .buttonStyle(.plain).foregroundStyle(Palette.muted).disabled(isLoading).help("Обновить награды")
            }
            if let snapshot, !snapshot.groups.isEmpty {
                HStack(spacing: 10) {
                    Pill(text: "Победы: \(snapshot.wins)", icon: "trophy.fill", accent: true)
                    Pill(text: "Номинации: \(snapshot.nominations)")
                }
                Picker("Награды", selection: $filter) {
                    ForEach(AwardFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(maxWidth: 340)
                if groups.isEmpty { Text("В выбранной категории нет записей.").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.vertical, 8) }
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            if expanded.contains(group.id) { expanded.remove(group.id) } else { expanded.insert(group.id) }
                        } label: {
                            HStack(spacing: 14) {
                                AwardArtwork(group: group).frame(width: 48, height: 68).clipShape(RoundedRectangle(cornerRadius: 7))
                                VStack(alignment: .leading, spacing: 7) {
                                    Text(group.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.text).multilineTextAlignment(.leading)
                                    Text(group.years).font(.system(size: 11)).foregroundStyle(Palette.muted)
                                    HStack(spacing: 12) {
                                        if group.wins > 0 { Text("Победы: \(group.wins)").foregroundStyle(Palette.accent) }
                                        if group.nominations > 0 { Text("Номинации: \(group.nominations)").foregroundStyle(Palette.muted) }
                                    }.font(.system(size: 10, weight: .medium))
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: expanded.contains(group.id) ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.muted)
                            }.padding(12).contentShape(Rectangle())
                        }.buttonStyle(.plain).help("Показать номинации: \(group.title)")
                        if expanded.contains(group.id) {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(group.items) { item in
                                    HStack(alignment: .top, spacing: 9) {
                                        Image(systemName: item.winning == true ? "checkmark.seal.fill" : "circle")
                                            .font(.system(size: 11)).foregroundStyle(item.winning == true ? Palette.accent : Palette.muted).padding(.top, 2)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.category).font(.system(size: 12)).foregroundStyle(Palette.text).fixedSize(horizontal: false, vertical: true)
                                            Text([item.nomination?.award?.year.map(String.init), item.resultTitle].compactMap { $0 }.joined(separator: " · "))
                                                .font(.system(size: 10)).foregroundStyle(Palette.muted)
                                        }
                                    }
                                }
                            }.padding(.leading, 18).padding(.trailing, 16).padding(.bottom, 16)
                        }
                    }.background(Palette.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).stroke(Palette.line, lineWidth: 1) }
                }
                if snapshot.hasNext {
                    Text("Показана часть записей. Счётчики относятся к загруженным наградам.").font(.system(size: 10)).foregroundStyle(Palette.muted)
                    Button("Показать ещё награды", action: loadMore).buttonStyle(AccentButton(secondary: true)).disabled(isLoading)
                }
                if snapshot.fromMovieCard {
                    Text("Сведения из карточки фильма. Полный список пока недоступен.").font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                if let error { failure(error) }
                Text("По данным ПоискКино. Нажмите на премию, чтобы посмотреть категории и результаты.").font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
            } else if isLoading {
                Text("Загружаем награды…").font(.system(size: 12)).foregroundStyle(Palette.muted)
            } else if let error {
                failure(error)
            } else {
                Text("ПоискКино пока не передал сведения о наградах этого фильма.").font(.system(size: 12)).foregroundStyle(Palette.muted).lineSpacing(4)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func failure(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(message).font(.system(size: 11)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            Button("Повторить", action: retry).buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent).disabled(isLoading)
        }
    }
}

private struct AwardArtwork: View {
    let group: MovieAwardGroup
    private static let images: [String: NSImage] = {
        var images: [String: NSImage] = [:]
        for award in AwardCatalog.definitions {
            if let url = Bundle.module.url(forResource: award.slug, withExtension: "jpg", subdirectory: "AwardImages"),
               let image = NSImage(contentsOf: url) { images[award.slug] = image }
        }
        return images
    }()
    var body: some View {
        if let image = Self.images[group.id] {
            Image(nsImage: image).renderingMode(.original).resizable().scaledToFit().background(Color.white)
        } else {
            CachedArtworkView(url: group.logoURL, symbol: "trophy")
        }
    }
}
