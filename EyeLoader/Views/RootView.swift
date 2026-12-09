import SwiftUI

struct RootView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.scenePhase) private var scenePhase

    @State private var showSettings = false
    @State private var showThemeSheet = false
    @State private var showTabs = false
    @State private var showLibrary = false
    @State private var libraryStart: LibraryTab = .bookmarks

    private var clipboardAlertBinding: Binding<Bool> {
        Binding(
            get: { downloads.clipboardCandidate != nil },
            set: { shown in
                if !shown { downloads.clipboardCandidate = nil }
            }
        )
    }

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
        .overlay(alignment: .top) {
            if let text = downloads.toast {
                Button {
                    libraryStart = .downloads
                    showLibrary = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text(text).lineLimit(1)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.accent))
                    .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 3)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: downloads.toast)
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
        .alert("Download link detected",
               isPresented: clipboardAlertBinding,
               presenting: downloads.clipboardCandidate) { url in
            Button("Download") { downloads.enqueue(url: url) }
            Button("Ignore", role: .cancel) { }
        } message: { url in
            Text(url.absoluteString)
        }
        .onAppear { downloads.checkClipboard() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { downloads.checkClipboard() }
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
