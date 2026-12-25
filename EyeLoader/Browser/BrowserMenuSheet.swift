import SwiftUI

/// Bottom menu: page actions as tiles, Library as full-width rows, then tools.
/// Switch-style tiles (Desktop, Dark page, Scripts) glow in the accent color while they are on.
struct BrowserMenuSheet: View {
    @ObservedObject var tab: BrowserTab
    /// Actions that open another sheet / the find bar. RootView closes this menu first, then runs them.
    var onFind: () -> Void
    var onLibrary: (LibraryTab) -> Void
    var onSettings: () -> Void

    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var bookmarks: BookmarkStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var userScripts: UserScriptStore
    @ObservedObject private var scriptBridge = UserScriptBridge.shared
    @Environment(\.dismiss) private var dismiss

    @State private var confirmClear = false
    @State private var showSite = false
    @State private var showUrlLog = false
    @State private var readerArticle: ReaderArticle?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    /// The page URL when a real web page is showing (find / bookmark / share / dark page need one).
    private var pageURL: URL? {
        guard !tab.isHome, let url = tab.url, url.scheme?.hasPrefix("http") == true else { return nil }
        return url
    }

    private var isBookmarked: Bool {
        guard let url = pageURL else { return false }
        return bookmarks.contains(url)
    }

    /// GM_registerMenuCommand entries of the scripts running on this page.
    private var scriptCommands: [ScriptCommand] {
        scriptBridge.commands(for: tab.webView)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header

                group("Page") {
                    tile("Find", "text.magnifyingglass", enabled: pageURL != nil) { onFind() }
                    tile("Desktop", "desktopcomputer", active: tab.desktopMode) {
                        tab.toggleDesktopMode()
                        dismiss()
                    }
                    tile("Dark page", "moon.fill", active: tab.forceDark, enabled: pageURL != nil) {
                        tab.toggleForceDark()
                        dismiss()
                    }
                    tile(isBookmarked ? "Saved" : "Bookmark",
                         isBookmarked ? "star.fill" : "star",
                         active: isBookmarked,
                         enabled: pageURL != nil) {
                        toggleBookmark()
                        dismiss()
                    }

                    shareTile
                    tile("Site", "slider.horizontal.3", enabled: pageURL != nil) { showSite = true }
                    tile("Reader", "text.alignleft", enabled: pageURL != nil) {
                        tab.extractReaderArticle { article in
                            if let article = article {
                                readerArticle = article
                            } else {
                                downloads.showToast("No readable article content found")
                            }
                        }
                    }
                    tile("PDF", "doc.richtext", enabled: pageURL != nil) {
                        PageTools.savePDF(tab: tab)
                        dismiss()
                    }
                    tile("Screenshot", "camera.viewfinder", enabled: pageURL != nil) {
                        PageTools.saveScreenshot(tab: tab)
                        dismiss()
                    }
                }

                librarySection

                group("Tools") {
                    tile("Scripts", "curlybraces", active: userScripts.enabled) {
                        userScripts.enabled.toggle()
                    }
                    tile("URL Log", "link", badge: tab.urlLogCount) { showUrlLog = true }
                    tile("Settings", "gearshape") { onSettings() }
                    tile("Clear Data", "trash", destructive: true) { confirmClear = true }
                }

                if !scriptCommands.isEmpty {
                    commandsSection
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 16)
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showSite) {
            SiteSettingsSheet(tab: tab)
        }
        .sheet(isPresented: $showUrlLog) {
            UrlLogSheet(tab: tab)
        }
        .sheet(item: $readerArticle) { article in
            ReaderModeView(article: article)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Clear browsing data", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                history.clear()
                finish("History cleared")
            }
            Button("Clear Cookies & Site Data", role: .destructive) {
                BrowserData.clearSiteData()
                finish("Cookies and site data cleared")
            }
            Button("Clear Everything", role: .destructive) {
                history.clear()
                BrowserData.clearSiteData()
                finish("History and site data cleared")
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Clearing site data signs you out of websites. Bookmarks and downloaded files are kept.")
        }
    }

    // MARK: Pieces

    /// Current page card: site icon, title, host, and a New Tab button.
    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            if let url = pageURL {
                SiteIcon(url: url, title: tab.title, size: 44)
            } else {
                NovaLogoMark(size: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tab.isHome ? "NovaSurf" : tab.title)
                    .font(Theme.Typo.headline)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(pageURL?.host ?? "Menu")
                    .font(Theme.Typo.footnote)
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                Haptics.tap()
                browser.newTab()
                dismiss()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.accentSoft))
            }
            .buttonStyle(.novaPress)
            .accessibilityLabel("New Tab")
        }
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            sectionTitle("Library")
            VStack(spacing: 0) {
                libraryRow(.bookmarks, "star.fill", Theme.accent, "\(bookmarks.items.count) saved")
                Divider().padding(.leading, 58)
                libraryRow(.history, "clock.fill", Theme.warning, "\(history.entries.count) visits")
                Divider().padding(.leading, 58)
                libraryRow(.downloads, "arrow.down", Theme.success,
                           downloads.activeCount > 0 ? "\(downloads.activeCount) active" : "\(downloads.items.count) items")
            }
            .novaSurface(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
            .novaShadow(.low)
        }
    }

    private func libraryRow(_ target: LibraryTab, _ symbol: String, _ tint: Color, _ detail: String) -> some View {
        Button {
            Haptics.tap()
            onLibrary(target)
        } label: {
            HStack(spacing: Theme.Space.m) {
                NovaIconTile(symbol: symbol, tint: tint, size: 32)
                Text(target.rawValue)
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(Theme.textPrimary)
                Spacer(minLength: 0)
                Text(detail)
                    .font(Theme.Typo.footnote)
                    .foregroundColor(Theme.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.novaPress)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(Theme.Typo.captionStrong)
            .foregroundColor(Theme.textSecondary)
            .padding(.leading, 6)
    }

    /// A labelled card holding one grid of tiles.
    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            sectionTitle(title)
            LazyVGrid(columns: columns, spacing: Theme.Space.m) {
                content()
            }
            .padding(Theme.Space.m)
            .novaSurface(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
            .novaShadow(.low)
        }
    }

    /// Commands that userscripts registered with GM_registerMenuCommand on this page.
    private var commandsSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            sectionTitle("Script commands")
            ForEach(scriptCommands) { command in
                Button {
                    Haptics.tap()
                    scriptBridge.run(command, in: tab.webView)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.accentGradient)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(command.caption)
                                .font(Theme.Typo.subheadlineStrong)
                                .foregroundColor(Theme.textPrimary)
                                .lineLimit(1)
                            Text(command.scriptName)
                                .font(Theme.Typo.caption)
                                .foregroundColor(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .novaSurface(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
                }
                .buttonStyle(.novaPress)
            }
        }
    }

    @ViewBuilder
    private var shareTile: some View {
        if let url = pageURL {
            ShareLink(item: url) {
                label("Share", "square.and.arrow.up", active: false, destructive: false, badge: 0)
            }
            .buttonStyle(.novaPress)
        } else {
            label("Share", "square.and.arrow.up", active: false, destructive: false, badge: 0)
                .opacity(0.4)
        }
    }

    private func tile(_ title: String,
                      _ icon: String,
                      active: Bool = false,
                      enabled: Bool = true,
                      destructive: Bool = false,
                      badge: Int = 0,
                      action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            label(title, icon, active: active, destructive: destructive, badge: badge)
        }
        .buttonStyle(.novaPress)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func label(_ title: String, _ icon: String, active: Bool, destructive: Bool, badge: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous)
        return VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(destructive ? Theme.danger : (active ? Color.white : Theme.textPrimary))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(tileBackground(shape, active: active, destructive: destructive))
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Text("\(badge)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accent))
                            .offset(x: -6, y: 6)
                    }
                }
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func tileBackground(_ shape: RoundedRectangle, active: Bool, destructive: Bool) -> some View {
        if active {
            shape.fill(Theme.accentGradient)
                .shadow(color: Theme.accent.opacity(0.35), radius: 8, x: 0, y: 3)
        } else if destructive {
            shape.fill(Theme.danger.opacity(0.12))
        } else {
            shape.fill(Theme.fill)
        }
    }

    // MARK: Actions

    private func toggleBookmark() {
        guard let url = pageURL else { return }
        bookmarks.toggle(title: tab.title, url: url)
    }

    private func finish(_ text: String) {
        downloads.showToast(text)
        dismiss()
    }
}
