import SwiftUI

@main
struct EyeLoaderApp: App {
    @StateObject private var themeManager = ThemeManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
    }
}
