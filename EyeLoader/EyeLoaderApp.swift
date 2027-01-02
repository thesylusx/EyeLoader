import SwiftUI
import UIKit
import UserNotifications

/// Needed so iOS can wake the app for finished background downloads.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Allow userscript notifications to appear while NovaSurf is open.
        UNUserNotificationCenter.current().delegate = UserScriptBridge.shared
        // Creates the background session early, also when the app is relaunched in the background.
        _ = DownloadManager.shared
        // Watches download status changes to post local notifications (also while running in the background).
        DownloadNotifier.shared.start()
        // Resumes downloads that failed because of a network drop once the connection is back.
        NetworkAutoResume.shared.start()
        return true
    }

    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        DownloadManager.shared.backgroundCompletionHandler = completionHandler
    }
}

@main
struct EyeLoaderApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject private var themeManager = ThemeManager()
    @StateObject private var history: HistoryStore
    @StateObject private var bookmarks = BookmarkStore()
    @StateObject private var shortcuts = ShortcutStore()
    @StateObject private var wallpaper = WallpaperStore()
    @StateObject private var downloads = DownloadManager.shared
    @StateObject private var userScripts: UserScriptStore
    @StateObject private var browser: BrowserManager

    init() {
        let historyStore = HistoryStore()
        let scriptStore = UserScriptStore()
        _history = StateObject(wrappedValue: historyStore)
        _userScripts = StateObject(wrappedValue: scriptStore)
        _browser = StateObject(wrappedValue: BrowserManager(history: historyStore, userScripts: scriptStore))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(themeManager)
                .environmentObject(history)
                .environmentObject(bookmarks)
                .environmentObject(shortcuts)
                .environmentObject(wallpaper)
                .environmentObject(downloads)
                .environmentObject(userScripts)
                .environmentObject(browser)
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
    }
}
