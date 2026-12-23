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
    /// Tab that was in front before the last tab switch (its custom player request must not outlive the switch).
    @State private var lastActiveTab: BrowserTab?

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
        .onChange(of: browser.activeTabID) { _ in
            // The custom player belongs to its tab: leaving the tab must not leave a pending request that
            // re-opens a detached player later, and the page video there is released (stays paused).
            if let old = lastActiveTab, old !== browser.activeTab {
                if old.playRequest != nil {
                    old.playRequest = nil
                    old.resumeInlineVideo(at: -1, playing: false)
                }
                old.releasePlayerModel()
            }
            lastActiveTab = browser.activeTab
        }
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
            if let text = downloads.toast, browser.activeTab?.isCSSVideoFullscreen != true {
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
            if browser.activeTab?.isCSSVideoFullscreen != true {
                GeometryReader { geo in
                    DownloadFlightLayer(
                        flights: flights,
                        target: anchor.map { geo[$0] },
                        frame: geo.frame(in: .global)
                    )
                }
                .allowsHitTesting(false)
            }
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
            lastActiveTab = browser.activeTab
            downloads.checkClipboard()
            flights.prime(downloads.items.map { $0.id })
        }
        .onChange(of: downloads.items.map { $0.id }) { ids in
            flights.sync(ids: ids, manager: downloads)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                downloads.checkClipboard()
            } else if let tab = browser.activeTab, tab.isCSSVideoFullscreen {
                tab.exitCSSFullscreen()
            }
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

/// Persistent native controls for CSS fullscreen.
private struct FullscreenOverlay: View {
    let rotated: Bool
    let isPaused: Bool
    let isMuted: Bool
    let currentTime: Double
    let duration: Double
    let onRotate: () -> Void
    let onExit: () -> Void
    let onPlayPause: () -> Void
    let onSkipBack: () -> Void
    let onSkipForward: () -> Void
    let onMute: () -> Void
    let onSeek: (Double) -> Void

    @State private var scrubberValue: Double = 0
    @State private var isScrubbing = false

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 50).onEnded { value in
                    if value.translation.height > 100 { onExit() }
                })

            VStack(spacing: 0) {
                HStack {
                    controlButton("xmark", action: onExit, label: "Exit fullscreen")
                    Spacer()
                    controlButton(rotated ? "rotate.left" : "rotate.right",
                                  action: onRotate, label: "Rotate video")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 12) {
                    Slider(
                        value: $scrubberValue,
                        in: 0...max(duration.isFinite ? duration : 0, 1),
                        onEditingChanged: { editing in
                            isScrubbing = editing
                            if !editing { onSeek(scrubberValue) }
                        }
                    )
                    .tint(.white)

                    HStack {
                        Text(timeText(isScrubbing ? scrubberValue : currentTime))
                        Spacer()
                        Text(timeText(duration))
                    }
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)

                    HStack(spacing: 30) {
                        controlButton("gobackward.10", action: onSkipBack, label: "Back 10 seconds")
                        controlButton(isPaused ? "play.fill" : "pause.fill",
                                      action: onPlayPause,
                                      label: isPaused ? "Play" : "Pause")
                        controlButton("goforward.10", action: onSkipForward, label: "Forward 10 seconds")
                        controlButton(isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                      action: onMute, label: isMuted ? "Unmute" : "Mute")
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 18)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { scrubberValue = max(0, currentTime) }
        .onChange(of: currentTime) { value in
            if !isScrubbing { scrubberValue = max(0, value) }
        }
        .onChange(of: duration) { value in
            if !isScrubbing { scrubberValue = min(max(0, currentTime), max(value, 0)) }
        }
    }

    private func controlButton(_ symbol: String, action: @escaping () -> Void, label: String) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .contentShape(Circle())
        }
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
/// One tab's screen. Web content on top, then (bottom-up) address bar and the bottom bar for thumb reach.
private struct BrowserScreen: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject private var browser: BrowserManager
    let onThemeLongPress: () -> Void
    let onSettings: () -> Void
    let onLibrary: (LibraryTab) -> Void
    let onTabs: () -> Void
    let onMenu: () -> Void

    @State private var editingAddress = false
    @State private var snapshotImage: UIImage?
    @State private var snapshotVisible = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                BrowserContentView(tab: tab, onThemeLongPress: onThemeLongPress,
                                  onSettings: onSettings, onLibrary: onLibrary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(tab.isCSSVideoFullscreen ? .all : [])
                if !tab.isCSSVideoFullscreen {
                    if !tab.isHome && !editingAddress && tab.isVideoPlaying && !tab.mediaBarHidden {
                        MediaPlayingBar(tab: tab).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if !tab.isHome {
                        AddressBar(tab: tab, isEditing: $editingAddress, onThemeLongPress: onThemeLongPress)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if !editingAddress {
                        BrowserBottomBar(tab: tab, onDownloads: { onLibrary(.downloads) },
                                         onTabs: onTabs, onMenu: onMenu)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            if tab.isCSSVideoFullscreen {
                FullscreenOverlay(
                    rotated: tab.isCSSVideoRotated,
                    isPaused: tab.cssPaused,
                    isMuted: tab.cssMuted,
                    currentTime: tab.cssCurrentTime,
                    duration: tab.cssDuration,
                    onRotate: { tab.rotateCSSFullscreen() },
                    onExit: { tab.exitCSSFullscreen() },
                    onPlayPause: { tab.togglePlayCSSFullscreen() },
                    onSkipBack: { tab.skipCSSFullscreen(-10) },
                    onSkipForward: { tab.skipCSSFullscreen(10) },
                    onMute: { tab.toggleMuteCSSFullscreen() },
                    onSeek: { tab.seekCSSFullscreen(to: $0) }
                )
                    .zIndex(100)
            }
            if snapshotVisible, let image = snapshotImage {
                Image(uiImage: image).resizable().scaledToFill().ignoresSafeArea()
                    .allowsHitTesting(false).transition(.opacity).zIndex(200)
            }
        }
        .animation(Motion.standard, value: tab.isHome)
        .animation(Motion.standard, value: editingAddress)
        .animation(Motion.standard, value: tab.isVideoPlaying)
        .animation(Motion.standard, value: tab.mediaBarHidden)
        .animation(.easeInOut(duration: 0.25), value: tab.isCSSVideoFullscreen)
        .onChange(of: tab.playRequest != nil) { open in
            if open { tab.suspendInlineVideoForCustomPlayer() }
        }
        .onChange(of: tab.cssFullscreenExpandRequest) { _ in
            enterFullscreenWithFade()
        }
        .onChange(of: tab.isCSSVideoFullscreen) { active in
            if !active { snapshotVisible = false; snapshotImage = nil }
        }
        .fullScreenCover(item: $tab.playRequest) { request in
            MediaPlayerView(url: request.url, title: request.title, headers: request.headers,
                            startAt: request.startAt, model: tab.playerModel(for: request),
                            downloadSource: PlayerDownloadSource(detector: tab.detector,
                                                                 src: request.pageSrc, duration: request.pageDuration),
                            onClose: { seconds, playing in
                                tab.resumeInlineVideo(at: seconds, playing: playing && browser.activeTab === tab)
                            })
        }
        .statusBarHidden(tab.isCSSVideoFullscreen)
        .persistentSystemOverlays(tab.isCSSVideoFullscreen ? .hidden : .automatic)
    }

    private func enterFullscreenWithFade() {
        tab.webView.takeSnapshot(with: nil) { image, _ in
            guard let image = image else { return }
            DispatchQueue.main.async {
                snapshotImage = image
                snapshotVisible = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    withAnimation(.easeOut(duration: 0.22)) { snapshotVisible = false }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { snapshotImage = nil }
                }
            }
        }
        tab.enterCSSFullscreen()
    }
}
