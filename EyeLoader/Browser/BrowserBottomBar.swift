import SwiftUI

/// Floating bottom navigation pill: back, forward, home, bookmark, library, tabs.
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
            barButton(isBookmarked ? "star.fill" : "star", enabled: canBookmark, tint: isBookmarked ? Theme.accent : nil) { toggleBookmark() }
            barButton("book", enabled: true, action: onLibrary)
            tabsButton
        }
        .padding(.horizontal, 8)
        .background(
            Capsule()
                .fill(Theme.surface)
                .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 5)
        )
        .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    private func barButton(_ icon: String,
                           enabled: Bool,
                           tint: Color? = nil,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(enabled ? (tint ?? Theme.textPrimary) : Theme.textSecondary.opacity(0.45))
                .frame(maxWidth: .infinity, minHeight: 50)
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
                .frame(maxWidth: .infinity, minHeight: 50)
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
