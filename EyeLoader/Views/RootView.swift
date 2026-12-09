import SwiftUI

struct RootView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var browser: BrowserManager

    @State private var showSettings = false
    @State private var showThemeSheet = false
    @State private var showTabs = false
    @State private var showLibrary = false

    var body: some View {
        VStack(spacing: 0) {
            if let tab = browser.activeTab {
                AddressBar(
                    tab: tab,
                    onThemeLongPress: { showThemeSheet = true },
                    onSettings: { showSettings = true }
                )
                .id(tab.id)

                BrowserContentView(tab: tab)
                    .id(tab.id)

                BrowserBottomBar(
                    tab: tab,
                    onLibrary: { showLibrary = true },
                    onTabs: { showTabs = true }
                )
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
        .sheet(isPresented: $showThemeSheet) {
            ThemeQuickSheet()
                .preferredColorScheme(themeManager.mode.colorScheme)
                .presentationDetents([.height(210)])
        }
        .sheet(isPresented: $showTabs) {
            TabSwitcherView()
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
        .sheet(isPresented: $showLibrary) {
            LibraryView()
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
    }
}
