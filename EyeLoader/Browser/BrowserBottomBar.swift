import SwiftUI
import UIKit

/// Floating bottom navigation pill: back, forward, home, downloads, tabs, menu.
/// While something downloads, a small live strip (count, percent, speed, time left) sits right above the pill.
/// Tabs button: tap = tab overview, long-press = new tab.
struct BrowserBottomBar: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject private var browser: BrowserManager

    var onDownloads: () -> Void
    var onTabs: () -> Void
    var onMenu: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DownloadLiveStrip(action: onDownloads)
            pill
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    private var pill: some View {
        HStack(spacing: 0) {
            barButton("chevron.left", label: "Back", enabled: tab.backEnabled) { tab.goBack() }
            barButton("chevron.right", label: "Forward", enabled: tab.forwardEnabled) { tab.goForward() }
            barButton("house", label: "Home", enabled: true) { tab.goHome() }
            DownloadsBarButton(action: onDownloads)
            tabsButton
            barButton("ellipsis", label: "Menu", enabled: true, action: onMenu)
        }
        .padding(.horizontal, Theme.Space.s)
        .background(
            Capsule()
                .fill(Theme.surface)
                .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 5)
        )
        .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
    }

    private func barButton(_ icon: String,
                           label: String,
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
        .accessibilityLabel(label)
    }

    private var tabsButton: some View {
        Text("\(browser.tabs.count)")
            .font(Theme.Typo.captionStrong)
            .foregroundColor(Theme.textPrimary)
            .frame(width: 24, height: 24)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Theme.textPrimary, lineWidth: 1.8)
            )
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTabs)
            .onLongPressGesture(minimumDuration: 0.4) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                browser.newTab()
            }
            .accessibilityLabel("Tabs")
            .accessibilityAddTraits(.isButton)
    }
}
