import SwiftUI

@main
struct EyeLoaderApp: App {
    @StateObject private var themeManager = ThemeManager()
    @StateObject private var history: HistoryStore
    @StateObject private var bookmarks = BookmarkStore()
    @StateObject private var shortcuts = ShortcutStore()
    @StateObject private var wallpaper = WallpaperStore()
    @StateObject private var browser: BrowserManager

    init() {
        let historyStore = HistoryStore()
        _history = StateObject(wrappedValue: historyStore)
        _browser = StateObject(wrappedValue: BrowserManager(history: historyStore))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(themeManager)
                .environmentObject(history)
                .environmentObject(bookmarks)
                .environmentObject(shortcuts)
                .environmentObject(wallpaper)
                .environmentObject(browser)
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
    }
}
