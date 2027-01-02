import SwiftUI

/// Aloha-style bottom menu: a grid of quick actions for the current page.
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                LazyVGrid(columns: columns, spacing: 14) {
                    tile("Find", "text.magnifyingglass", enabled: pageURL != nil) { onFind() }
                    tile("Desktop", "desktopcomputer", active: tab.desktopMode) {
                        tab.toggleDesktopMode()
                        dismiss()
                    }
                    tile("Dark page", "moon.fill", active: tab.forceDark, enabled: pageURL != nil) {
                        tab.toggleForceDark()
                        dismiss()
                    }
                    tile(isBookmarked ? "Bookmarked" : "Bookmark",
                         isBookmarked ? "star.fill" : "star",
                         active: isBookmarked,
                         enabled: pageURL != nil) {
                        toggleBookmark()
                        dismiss()
                    }

                    tile("Bookmarks", "book") { onLibrary(.bookmarks) }
                    tile("History", "clock.arrow.circlepath") { onLibrary(.history) }
                    tile("Downloads", "arrow.down.circle", badge: downloads.activeCount) { onLibrary(.downloads) }
                    tile("New Tab", "plus.square.on.square") {
                        browser.newTab()
                        dismiss()
                    }

                    shareTile
                    tile("Scripts", "curlybraces", active: userScripts.enabled) {
                        userScripts.enabled.toggle()
                    }
                    tile("Settings", "gearshape") { onSettings() }
                    tile("Clear Data", "trash", destructive: true) { confirmClear = true }

                    tile("Site", "slider.horizontal.3", enabled: pageURL != nil) { showSite = true }
                    tile("PDF", "doc.richtext", enabled: pageURL != nil) {
                        PageTools.savePDF(tab: tab)
                        dismiss()
                    }
                    tile("Screenshot", "camera.viewfinder", enabled: pageURL != nil) {
                        PageTools.saveScreenshot(tab: tab)
                        dismiss()
                    }
                    tile("URL Log", "link", badge: tab.urlLogCount) { showUrlLog = true }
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
        .sheet(isPresented: $showSite) {
            SiteSettingsSheet(tab: tab)
        }
        .sheet(isPresented: $showUrlLog) {
            UrlLogSheet(tab: tab)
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

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tab.isHome ? "NovaSurf" : tab.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(pageURL?.host ?? "Menu")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Menu")
        }
    }

    /// Commands that userscripts registered with GM_registerMenuCommand on this page.
    private var commandsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Script commands")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
            ForEach(scriptCommands) { command in
                Button {
                    scriptBridge.run(command, in: tab.webView)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(command.caption)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Theme.textPrimary)
                                .lineLimit(1)
                            Text(command.scriptName)
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var shareTile: some View {
        if let url = pageURL {
            ShareLink(item: url) {
                label("Share", "square.and.arrow.up", active: false, destructive: false, badge: 0)
            }
            .buttonStyle(.plain)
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
        Button(action: action) {
            label(title, icon, active: active, destructive: destructive, badge: badge)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private func label(_ title: String, _ icon: String, active: Bool, destructive: Bool, badge: Int) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(destructive ? Color.red : (active ? Color.white : Theme.accent))
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(active ? Theme.accent : Theme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.surfaceStroke, lineWidth: active ? 0 : 1)
                )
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
