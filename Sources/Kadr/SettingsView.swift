import SwiftUI
import FilmCore

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var key = ""
    @State private var poiskKey = ""
    @State private var testingPoisk = false
    @State private var poiskMessage: String?
    @State private var testing = false
    @State private var testMessage: String?
    @State private var testSuccess = false
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack { Text("Настройки").font(.system(size: 29, weight: .medium)); Spacer(); Text("ROOVIE 3.1.0").font(.system(size: 9, weight: .semibold)).tracking(2).foregroundStyle(Palette.muted) }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("TMDb API", systemImage: "key.horizontal").font(.system(size: 15, weight: .semibold))
                        Text("Ключ нужен для поиска и загрузки информации о фильмах. Он хранится в Связке ключей macOS.").font(.system(size: 12)).foregroundStyle(Palette.muted).lineSpacing(4)
                        SecureField("API-ключ или Read Access Token", text: $key).textFieldStyle(.plain).padding(13).background(Palette.surface, in: RoundedRectangle(cornerRadius: 9)).accessibilityLabel("API-ключ или Read Access Token TMDb")
                        HStack {
                            Button {
                                testing = true; testMessage = nil
                                Task {
                                    do {
                                        _ = try await MovieAPI().search("Интерстеллар", key: key.trimmingCharacters(in: .whitespacesAndNewlines))
                                        testSuccess = true; testMessage = "Подключение работает"
                                    } catch { testSuccess = false; testMessage = AppModel.message(error) }
                                    testing = false
                                }
                            } label: { HStack { if testing { DotSpinner(size: 16) }; Text("Проверить подключение") } }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Palette.accent).disabled(testing || key.isEmpty)
                            Spacer()
                            Link("Получить ключ ↗", destination: URL(string: "https://www.themoviedb.org/settings/api")!).font(.system(size: 11)).foregroundStyle(Palette.muted)
                        }
                        if let testMessage { Text(testMessage).font(.system(size: 11)).foregroundStyle(testSuccess ? .green : .orange).fixedSize(horizontal: false, vertical: true) }
                    }
                    Rectangle().fill(Palette.line).frame(height: 1)
                    VStack(alignment: .leading, spacing: 12) {
                        Label("ПоискКино · оценки и площадки", systemImage: "key.horizontal").font(.system(size: 15, weight: .semibold))
                        Text("Оценки Кинопоиска и IMDb, ссылки на онлайн-кинотеатры. Поиск и данные фильма загружаются из TMDb.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                        SecureField("API-ключ ПоискКино", text: $poiskKey).textFieldStyle(.plain).padding(13)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 9))
                        HStack {
                            Button {
                                testingPoisk = true; poiskMessage = nil
                                Task {
                                    do {
                                        _ = try await PoiskKinoAPI().enrich(Movie(id: 258687), key: poiskKey, force: true)
                                        poiskMessage = "Подключение работает"
                                    } catch { poiskMessage = error.localizedDescription }
                                    testingPoisk = false
                                }
                            } label: { HStack { if testingPoisk { DotSpinner(size: 16) }; Text("Проверить ПоискКино") } }
                                .buttonStyle(.plain).foregroundStyle(Palette.accent).font(.system(size: 12)).disabled(testingPoisk || poiskKey.isEmpty)
                            Spacer()
                            Link("Получить ключ ↗", destination: URL(string: "https://poiskkino.dev/")!).font(.system(size: 11)).foregroundStyle(Palette.muted)
                        }
                        if let poiskMessage { Text(poiskMessage).font(.system(size: 11)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                    }
                    Rectangle().fill(Palette.line).frame(height: 1)
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Ваша коллекция", systemImage: "externaldrive").font(.system(size: 15, weight: .semibold))
                        Text("Фильмы, оценки и заметки сохраняются на этом Mac. Экспортируйте файл для резервной копии или переноса.").font(.system(size: 12)).foregroundStyle(Palette.muted).lineSpacing(4)
                        HStack(spacing: 12) {
                            Button("Экспорт…", action: model.exportLibrary).buttonStyle(AccentButton(secondary: true))
                            Button("Импорт…", action: model.importLibrary).buttonStyle(AccentButton(secondary: true))
                            Spacer()
                            Button("Папка данных") { NSWorkspace.shared.selectFile(model.repository.fileURL.path, inFileViewerRootedAtPath: model.repository.fileURL.deletingLastPathComponent().path) }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.muted)
                        }
                        Text("При импорте коллекции объединяются. Для повторяющихся фильмов сохраняется более свежая запись.").font(.system(size: 10)).foregroundStyle(Palette.muted).lineSpacing(3)
                    }
                }
            }.scrollIndicators(.hidden)
            Spacer(minLength: 0)
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    BrandLogo(name: "tmdb").frame(width: 65, height: 14)
                    Text("This product uses the TMDB API but is not endorsed or certified by TMDB.").fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: 280, alignment: .leading).font(.system(size: 10)).foregroundStyle(Palette.muted)
                Spacer()
                Button("Отмена") { dismiss() }.buttonStyle(AccentButton(secondary: true))
                Button("Сохранить") { if model.saveSettings(key: key, poiskKey: poiskKey) { dismiss() } }.buttonStyle(AccentButton()).keyboardShortcut(.defaultAction)
            }
        }.padding(30).frame(width: 600, height: 730).background(Palette.background).foregroundStyle(Palette.text)
            .onAppear { key = model.key; poiskKey = model.poiskKey }
    }
}
