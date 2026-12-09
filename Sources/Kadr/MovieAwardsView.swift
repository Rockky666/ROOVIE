import SwiftUI
import FilmCore

struct MovieAwardsView: View {
    let snapshot: MovieAwardsSnapshot?
    let isLoading: Bool
    let error: String?
    let retry: () -> Void
    let loadMore: () -> Void
    @State private var filter: AwardFilter = .all
    @State private var expanded: String?
    @State private var position: String?
    private enum AwardFilter { case all, wins, nominations }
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
                if isLoading { DotSpinner(size: 16) }
                Button(action: retry) { Image(systemName: "arrow.clockwise").font(.system(size: 12)) }
                    .buttonStyle(.plain).foregroundStyle(Palette.muted).disabled(isLoading).help("Обновить награды")
            }
            if let snapshot, !snapshot.groups.isEmpty {
                let awards = groups
                HStack {
                    Picker("Награды", selection: $filter) {
                        Text("Все").tag(AwardFilter.all)
                        Text("Победы · \(snapshot.wins)").tag(AwardFilter.wins)
                        Text("Номинации · \(snapshot.nominations)").tag(AwardFilter.nominations)
                    }.labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(maxWidth: 350)
                    Spacer()
                    if awards.count > 3 {
                        let index = awards.firstIndex { $0.id == position } ?? 0
                        arrow("chevron.left", "Предыдущая награда", disabled: index == 0) {
                            position = awards[max(0, index - 1)].id
                        }
                        arrow("chevron.right", "Следующая награда", disabled: index >= awards.count - 3) {
                            position = awards[min(index + 1, awards.count - 3)].id
                        }
                    }
                }
                if awards.isEmpty {
                    Text("В выбранной категории нет записей.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 14) {
                            ForEach(awards) { group in
                                AwardCard(group: group, selected: expanded == group.id) {
                                    expanded = expanded == group.id ? nil : group.id
                                }.containerRelativeFrame(.horizontal, count: 3, spacing: 14)
                            }
                        }.scrollTargetLayout()
                    }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
                        .scrollPosition(id: $position, anchor: .leading)
                        .onChange(of: filter) { _, _ in
                            expanded = nil
                            position = groups.first?.id
                        }
                    if let group = awards.first(where: { $0.id == expanded }) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(group.title).font(.system(size: 14, weight: .semibold))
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
                        }.padding(.horizontal, 4)
                    }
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
    private func arrow(_ icon: String, _ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.22)) { action() } } label: {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28).background(Palette.surface, in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.4 : 1).accessibilityLabel(label)
    }

    private func failure(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(message).font(.system(size: 11)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            Button("Повторить", action: retry).buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent).disabled(isLoading)
        }
    }
}

private struct AwardCard: View {
    let group: MovieAwardGroup
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                AwardArtwork(group: group).frame(width: 105, height: 104)
                Text(group.title).font(.system(size: 15, weight: .medium)).lineLimit(2)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.82).frame(height: 36)
                HStack(spacing: 12) {
                    if group.wins > 0 { Label("\(group.wins)", systemImage: "trophy.fill").foregroundStyle(Palette.goldText) }
                    if group.nominations > 0 { Label("\(group.nominations)", systemImage: "rosette").foregroundStyle(Palette.muted) }
                    if group.wins + group.nominations == 0 { Text(group.years).foregroundStyle(Palette.muted).lineLimit(1) }
                }.font(.system(size: 11, weight: .medium)).frame(height: 14)
            }.padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 200)
                .background(hovered || selected ? Palette.surface : Palette.background, in: RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Palette.accent : .white.opacity(hovered ? 0.8 : 0.43)) }
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .help("\(group.title) · \(group.years)\nПобеды: \(group.wins) · Номинации: \(group.nominations)")
            .accessibilityLabel("\(group.title), побед: \(group.wins), номинаций: \(group.nominations)")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct AwardArtwork: View {
    let group: MovieAwardGroup
    private static let images: [String: NSImage] = {
        var images: [String: NSImage] = [:]
        for award in AwardCatalog.definitions {
            if let url = Bundle.module.url(forResource: award.slug, withExtension: "png", subdirectory: "AwardImages"),
               let image = NSImage(contentsOf: url) { images[award.slug] = image }
        }
        return images
    }()
    var body: some View {
        if let image = Self.images[group.id] {
            Image(nsImage: image).renderingMode(.original).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            CachedArtworkView(url: group.logoURL, symbol: "trophy")
        }
    }
}
