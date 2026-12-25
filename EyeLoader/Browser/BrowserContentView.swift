import SwiftUI

/// Web view + start page + error page + load progress for one tab.
struct BrowserContentView: View {
    @ObservedObject var tab: BrowserTab
    var onThemeLongPress: () -> Void
    var onSettings: () -> Void
    var onLibrary: (LibraryTab) -> Void

    var body: some View {
        ZStack {
            WebViewContainer(webView: tab.webView, isLoading: tab.isLoading, isRefreshEnabled: !tab.isHome, onRefresh: { tab.reload() })

            if tab.isHome {
                StartPageView(
                    tab: tab,
                    onThemeLongPress: onThemeLongPress,
                    onSettings: onSettings,
                    onLibrary: onLibrary
                )
                .transition(.opacity)
            } else if let message = tab.errorMessage {
                ErrorPageView(message: message) { tab.reload() }
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: tab.isHome)
        .animation(Motion.standard, value: tab.errorMessage)
        .overlay(alignment: .top) {
            if tab.isLoading && !tab.isHome && !tab.isCSSVideoFullscreen {
                GeometryReader { geo in
                    Rectangle()
                        .fill(Theme.accent)
                        .frame(width: geo.size.width * CGFloat(tab.progress), height: 2)
                        .animation(Motion.standard, value: tab.progress)
                }
                .frame(height: 2)
                .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: tab.isLoading)
        .overlay(alignment: .leading) {
            // Left-edge swipe for popup tabs that have no page history left: closes the tab and returns to the
            // opener. While the page has history, the web view's own swipe-back works as before.
            if tab.isSpawned && !tab.canGoBack && !tab.isCSSVideoFullscreen {
                Color.clear
                    .frame(width: 24)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 16)
                            .onEnded { value in
                                if value.translation.width > 60 && abs(value.translation.height) < 120 {
                                    tab.requestClose()
                                }
                            }
                    )
            }
        }
    }
}

struct ErrorPageView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 42, weight: .light))
                .foregroundColor(Theme.accent)
            Text("Can't open this page")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
            Text(message)
                .font(.system(size: 14))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 32)
            Button("Try Again", action: onRetry)
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Capsule().fill(Theme.accent))
                .foregroundColor(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}
