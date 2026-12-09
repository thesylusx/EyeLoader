import SwiftUI

struct RootView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var browser: BrowserManager

    @State private var showSettings = false
    @State private var showThemeSheet = false
    @State private var showTabs = false
    @State private var showLibrary = false
    @State private var libraryStart: LibraryTab = .bookmarks

    var body: some View {
        VStack(spacing: 0) {
            if let tab = browser.activeTab {
                BrowserScreen(
                    tab: tab,
                    onThemeLongPress: { showThemeSheet = true },
                    onSettings: { showSettings = true },
                    onLibrary: { start in
                        libraryStart = start
                        showLibrary = true
                    },
                    onTabs: { showTabs = true }
                )
                .id(tab.id)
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
            LibraryView(initialTab: libraryStart)
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
    }
}

/// One tab's screen. Observes the tab so the address bar hides on the start page.
private struct BrowserScreen: View {
    @ObservedObject var tab: BrowserTab
    let onThemeLongPress: () -> Void
    let onSettings: () -> Void
    let onLibrary: (LibraryTab) -> Void
    let onTabs: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if !tab.isHome {
                AddressBar(
                    tab: tab,
                    onThemeLongPress: onThemeLongPress,
                    onSettings: onSettings
                )
            }

            BrowserContentView(
                tab: tab,
                onThemeLongPress: onThemeLongPress,
                onSettings: onSettings,
                onLibrary: onLibrary
            )

            BrowserBottomBar(
                tab: tab,
                onLibrary: { onLibrary(.bookmarks) },
                onTabs: onTabs
            )
        }
    }
}
