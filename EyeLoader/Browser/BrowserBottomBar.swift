import SwiftUI

/// Bottom navigation: back, forward, home, bookmark, library, tabs.
struct BrowserBottomBar: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var bookmarks: BookmarkStore

    var onLibrary: () -> Void
    var onTabs: () -> Void

    private var canBookmark: Bool {
        !tab.isHome && tab.url?.scheme?.hasPrefix("http") == true
    }

    private var isBookmarked: Bool {
        guard let url = tab.url else { return false }
        return bookmarks.contains(url)
    }

    var body: some View {
        HStack(spacing: 0) {
            barButton("chevron.left", enabled: tab.backEnabled) { tab.goBack() }
            barButton("chevron.right", enabled: tab.forwardEnabled) { tab.goForward() }
            barButton("house", enabled: true) { tab.goHome() }
            barButton(isBookmarked ? "star.fill" : "star", enabled: canBookmark) { toggleBookmark() }
            barButton("book", enabled: true, action: onLibrary)
            tabsButton
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(Rectangle().fill(Theme.surfaceStroke).frame(height: 1), alignment: .top)
    }

    private func barButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(enabled ? Theme.textPrimary : Theme.textSecondary.opacity(0.45))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var tabsButton: some View {
        Button(action: onTabs) {
            Text("\(browser.tabs.count)")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.textPrimary)
                .frame(width: 24, height: 24)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Theme.textPrimary, lineWidth: 1.8)
                )
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tabs")
    }

    private func toggleBookmark() {
        guard let url = tab.url else { return }
        bookmarks.toggle(title: tab.title, url: url)
    }
}
