import SwiftUI

@main struct RoovieApp: App {
    @StateObject private var model = AppModel()
    init() {
        if CommandLine.arguments.contains("--configure-key") {
            do {
                let data = FileHandle.standardInput.readDataToEndOfFile()
                guard let key = String(data: data, encoding: .utf8), !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { exit(2) }
                try Keychain.save(key); print("API key saved to macOS Keychain."); exit(0)
            } catch { fputs("Keychain configuration failed.\n", stderr); exit(1) }
        }
    }
    var body: some Scene {
        WindowGroup("ROOVIE") {
            ContentView().environmentObject(model).preferredColorScheme(.dark)
                .tint(Palette.accent).frame(minWidth: 1000, minHeight: 700)
        }
        .defaultSize(width: 1440, height: 1000)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Найти фильм") { NotificationCenter.default.post(name: .focusMovieSearch, object: nil) }.keyboardShortcut("k", modifiers: .command)
                Button("Поиск фильма") { NotificationCenter.default.post(name: .focusMovieSearch, object: nil) }.keyboardShortcut("f", modifiers: .command)
            }
            CommandMenu("Разделы") {
                Button("Коллекция") { model.changeSection(.collection) }.keyboardShortcut("1", modifiers: .command)
                Button("Смотреть позже") { model.changeSection(.watchlist) }.keyboardShortcut("2", modifiers: .command)
                Button("Марафон") { model.changeSection(.marathon) }.keyboardShortcut("3", modifiers: .command)
            }
            CommandGroup(after: .importExport) {
                Button("Импортировать коллекцию…", action: model.importLibrary)
                Button("Экспортировать коллекцию…", action: model.exportLibrary)
            }
            CommandGroup(replacing: .appSettings) { Button("Настройки…") { model.showSettings = true }.keyboardShortcut(",", modifiers: .command) }
        }
    }
}
extension Notification.Name { static let focusMovieSearch = Notification.Name("focusMovieSearch") }
