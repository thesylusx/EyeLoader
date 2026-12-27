import SwiftUI
import WebKit

/// Hosts a tab's WKWebView inside SwiftUI and adds native pull-to-refresh.
struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    let isLoading: Bool
    let isRefreshEnabled: Bool
    let onRefresh: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onRefresh: onRefresh)
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        context.coordinator.onRefresh = onRefresh
        context.coordinator.refreshControl.isEnabled = isRefreshEnabled
        attach(to: container)
        installRefreshControl(using: context.coordinator)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        context.coordinator.onRefresh = onRefresh
        context.coordinator.refreshControl.isEnabled = isRefreshEnabled
        if webView.superview !== container {
            attach(to: container)
        }
        installRefreshControl(using: context.coordinator)
        if isLoading {
            context.coordinator.didStartLoadingAfterRefresh = true
        } else if context.coordinator.didStartLoadingAfterRefresh {
            context.coordinator.refreshControl.endRefreshing()
            context.coordinator.didStartLoadingAfterRefresh = false
        }
    }

    private func attach(to container: UIView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
    }

    private func installRefreshControl(using coordinator: Coordinator) {
        webView.scrollView.alwaysBounceVertical = true
        if webView.scrollView.refreshControl !== coordinator.refreshControl {
            webView.scrollView.refreshControl = coordinator.refreshControl
        }
    }

    final class Coordinator: NSObject {
        let refreshControl = UIRefreshControl()
        var onRefresh: () -> Void
        var didStartLoadingAfterRefresh = false

        init(onRefresh: @escaping () -> Void) {
            self.onRefresh = onRefresh
            super.init()
            refreshControl.addTarget(self, action: #selector(didPullToRefresh), for: .valueChanged)
        }

        @objc private func didPullToRefresh() {
            didStartLoadingAfterRefresh = false
            onRefresh()
        }
    }
}
