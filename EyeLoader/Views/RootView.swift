import SwiftUI

struct RootView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var userScripts: UserScriptStore
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var flights = DownloadFlightCoordinator()

    @State private var showSettings = false
    @State private var showThemeSheet = false
    @State private var showTabs = false
    @State private var showLibrary = false
    @State private var showMenu = false
    @State private var libraryStart: LibraryTab = .bookmarks

    private var clipboardAlertBinding: Binding<Bool> {
        Binding(
            get: { downloads.clipboardCandidate != nil },
            set: { shown in
                if !shown { downloads.clipboardCandidate = nil }
            }
        )
    }

    private var scriptAlertBinding: Binding<Bool> {
        Binding(
            get: { browser.pendingUserScriptURL != nil },
            set: { shown in
                if !shown { browser.pendingUserScriptURL = nil }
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
                    onTabs: { showTabs = true },
                    onMenu: { showMenu = true }
                )
                .id(tab.id)
                .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: browser.activeTabID)
        .alert("Install userscript?",
               isPresented: scriptAlertBinding,
               presenting: browser.pendingUserScriptURL) { url in
            Button("Install") { installScript(url) }
            Button("Cancel", role: .cancel) { }
        } message: { url in
            Text(url.absoluteString)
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
        .animation(Motion.standard, value: downloads.toast)
        .overlayPreferenceValue(DownloadIconAnchorKey.self) { anchor in
            GeometryReader { geo in
                DownloadFlightLayer(
                    flights: flights,
                    target: anchor.map { geo[$0] },
                    frame: geo.frame(in: .global)
                )
            }
            .allowsHitTesting(false)
        }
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
        .sheet(isPresented: $showMenu) {
            if let tab = browser.activeTab {
                BrowserMenuSheet(
                    tab: tab,
                    onFind: { afterMenu { tab.showFindBar() } },
                    onLibrary: { start in
                        afterMenu {
                            libraryStart = start
                            showLibrary = true
                        }
                    },
                    onSettings: { afterMenu { showSettings = true } }
                )
                .preferredColorScheme(themeManager.mode.colorScheme)
                .presentationDetents([.medium, .large])
            }
        }
        .alert("Download link detected",
               isPresented: clipboardAlertBinding,
               presenting: downloads.clipboardCandidate) { url in
            Button("Download") { downloads.enqueue(url: url) }
            Button("Ignore", role: .cancel) { }
        } message: { url in
            Text(url.absoluteString)
        }
        .onAppear {
            downloads.checkClipboard()
            flights.prime(downloads.items.map { $0.id })
        }
        .onChange(of: downloads.items.map { $0.id }) { ids in
            flights.sync(ids: ids, manager: downloads)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { downloads.checkClipboard() }
        }
        .environmentObject(flights)
    }

    /// Closes the menu first, then runs `work` once the sheet is gone (two sheets cannot swap instantly).
    private func afterMenu(_ work: @escaping () -> Void) {
        showMenu = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func installScript(_ url: URL) {
        Task {
            do {
                let script = try await userScripts.install(from: url)
                await MainActor.run { downloads.showToast("Userscript installed: \(script.name)") }
            } catch {
                await MainActor.run { downloads.showToast("Could not install the userscript") }
            }
        }
    }
}

/// One tab's screen. Web content on top, then (bottom-up) address bar and the bottom bar for thumb reach.
private struct BrowserScreen: View {
    @ObservedObject var tab: BrowserTab
    let onThemeLongPress: () -> Void
    let onSettings: () -> Void
    let onLibrary: (LibraryTab) -> Void
    let onTabs: () -> Void
    let onMenu: () -> Void

    @State private var editingAddress = false

    var body: some View {
        VStack(spacing: 0) {
            BrowserContentView(
                tab: tab,
                onThemeLongPress: onThemeLongPress,
                onSettings: onSettings,
                onLibrary: onLibrary
            )

            // Playing web video: slim bar with download + "open in the custom player" (see WebPlayerBridge.swift).
            if !tab.isHome && !editingAddress && tab.isVideoPlaying && !tab.mediaBarHidden {
                MediaPlayingBar(tab: tab)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !tab.isHome {
                AddressBar(
                    tab: tab,
                    isEditing: $editingAddress,
                    onThemeLongPress: onThemeLongPress
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !editingAddress {
                BrowserBottomBar(
                    tab: tab,
                    onDownloads: { onLibrary(.downloads) },
                    onTabs: onTabs,
                    onMenu: onMenu
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.standard, value: tab.isHome)
        .animation(Motion.standard, value: editingAddress)
        .animation(Motion.standard, value: tab.isVideoPlaying)
        .animation(Motion.standard, value: tab.mediaBarHidden)
        .fullScreenCover(item: $tab.playRequest) { request in
            MediaPlayerView(url: request.url,
                            title: request.title,
                            headers: request.headers,
                            startAt: request.startAt)
        }
    }
}
