import SwiftUI
import FilmCore

struct EpisodeTracker: View {
    let seasons: [Season]
    let loading: Bool
    @Binding var progress: EpisodeProgress?

    private var summary: String {
        guard !seasons.isEmpty else { return loading ? "Загружаем сезоны…" : "Нет данных о сезонах. Укажите серию вручную." }
        let regular = seasons.filter { $0.id != 0 }
        guard !regular.isEmpty else { return "Спецвыпуски" }
        let counts = regular.compactMap(\.count)
        let total = counts.count == regular.count ? "  ·  Серий: \(counts.reduce(Decimal.zero) { $0 + Decimal($1) }.description)" : ""
        return "Сезонов: \(regular.count)" + total
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Сезоны и серии").font(.system(size: 14, weight: .semibold))
                Spacer()
                if loading { DotSpinner(size: 14) }
            }
            Text(summary).font(.system(size: 12)).foregroundStyle(Palette.muted)
            if !seasons.isEmpty {
                DisclosureGroup("По сезонам") {
                    VStack(spacing: 7) {
                        ForEach(seasons) { season in
                            HStack {
                                Text(season.title)
                                Spacer()
                                Text(season.count.map { "Серий: \($0)" } ?? "Нет данных").foregroundStyle(Palette.muted)
                            }
                        }
                    }.padding(.top, 6)
                }.font(.system(size: 12))
            }
            if let mark = progress {
                HStack {
                    Text("Остановился на").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Button("Сбросить") { progress = nil }.buttonStyle(.plain).foregroundStyle(Palette.muted).font(.system(size: 11))
                }
                if seasons.isEmpty {
                    numberField("Сезон", value: mark.season, range: 0...9999) {
                        progress = EpisodeProgress(season: $0, episode: 1)
                    }
                } else {
                    Picker("Сезон", selection: Binding(get: { mark.season }, set: {
                        progress = EpisodeProgress(season: $0, episode: 1)
                    })) {
                        if !seasons.contains(where: { $0.id == mark.season }) {
                            Text("Сезон \(mark.season)").tag(mark.season)
                        }
                        ForEach(seasons) { s in
                            Text(s.title + (s.count.map { "  ·  серий: \($0)" } ?? "")).tag(s.id)
                        }
                    }.labelsHidden().frame(maxWidth: .infinity)
                }
                let count = seasons.first { $0.id == mark.season }?.count
                numberField("Серия", value: mark.episode, range: 1...max(mark.episode, count ?? 99999)) {
                    progress = EpisodeProgress(season: mark.season, episode: $0)
                }
            } else {
                Button {
                    progress = EpisodeProgress(season: seasons.first?.id ?? 1, episode: 1)
                } label: {
                    Label("Отметить серию", systemImage: "bookmark")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Palette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Palette.accent).font(.system(size: 12, weight: .medium))
            }
        }
    }

    private func numberField(_ name: String, value: Int, range: ClosedRange<Int>, update: @escaping (Int) -> Void) -> some View {
        let binding = Binding(get: { value }, set: { update(min(max(range.lowerBound, $0), range.upperBound)) })
        return HStack {
            Text(name)
            Spacer()
            TextField(name, value: binding, format: .number.grouping(.never))
                .multilineTextAlignment(.center).frame(width: 72).monospacedDigit()
            Stepper(name, value: binding, in: range).labelsHidden()
        }.font(.system(size: 13))
    }
}
