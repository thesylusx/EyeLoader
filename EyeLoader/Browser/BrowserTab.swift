import SwiftUI
import WebKit

/// One browser tab = one WKWebView + its observable state.
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate {
    let id = UUID()
    let webView: WKWebView

    @Published private(set) var title: String = "New Tab"
    @Published private(set) var url: URL?
    @Published private(set) var isLoading = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    /// true = the start page (shortcuts grid) is shown above the web view
    @Published var isHome = true
    @Published var errorMessage: String?

    /// Tab that opened this one (link with target=_blank, window.open, ad popup). Back / edge-swipe on the
    /// first page of a spawned tab closes it and returns to the parent.
    var parentID: UUID?
    /// A page download was handed to WebKit from this tab: do not stop its web view when the tab closes.
    var handedOffDownload = false

    var onVisit: ((String, URL) -> Void)?
    var onOpenInNewTab: ((URLRequest) -> Void)?
    var onRequestClose: (() -> Void)?

    private var observers: [NSKeyValueObservation] = []

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        // Safari-like user agent so sites serve normal mobile pages
        config.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1"

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        observe()
    }

    // MARK: Navigation state

    var isSpawned: Bool { parentID != nil }

    /// Spawned tabs can always go back: with no history left, back closes the tab.
    var backEnabled: Bool { (isHome ? (url != nil) : canGoBack) || isSpawned }
    var forwardEnabled: Bool { !isHome && canGoForward }

    func load(_ url: URL) {
        errorMessage = nil
        isHome = false
        webView.load(URLRequest(url: url))
    }

    func goBack() {
        if isHome {
            if url != nil {
                isHome = false
            } else if isSpawned {
                onRequestClose?()
            }
        } else if webView.canGoBack {
            webView.goBack()
        } else if isSpawned {
            onRequestClose?()
        }
    }

    func requestClose() {
        onRequestClose?()
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    func goHome() {
        isHome = true
    }

    func reloadOrStop() {
        if isLoading {
            webView.stopLoading()
        } else {
            reload()
        }
    }

    func reload() {
        errorMessage = nil
        if webView.url == nil, let url = url {
            webView.load(URLRequest(url: url))
        } else {
            webView.reload()
        }
    }

    // MARK: KVO

    private func observe() {
        observers = [
            webView.observe(\.title) { [weak self] _, _ in self?.refreshTitle() },
            webView.observe(\.url) { [weak self] wv, _ in
                self?.url = wv.url
                self?.refreshTitle()
            },
            webView.observe(\.estimatedProgress) { [weak self] wv, _ in self?.progress = wv.estimatedProgress },
            webView.observe(\.isLoading) { [weak self] wv, _ in self?.isLoading = wv.isLoading },
            webView.observe(\.canGoBack) { [weak self] wv, _ in self?.canGoBack = wv.canGoBack },
            webView.observe(\.canGoForward) { [weak self] wv, _ in self?.canGoForward = wv.canGoForward }
        ]
    }

    private func refreshTitle() {
        let raw = webView.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !raw.isEmpty {
            title = raw
        } else if let host = webView.url?.host {
            title = host
        } else {
            title = "New Tab"
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorMessage = nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        isHome = false
        errorMessage = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let current = webView.url, let scheme = current.scheme, scheme.hasPrefix("http") else { return }
        let raw = webView.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        onVisit?(raw.isEmpty ? (current.host ?? current.absoluteString) : raw, current)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    private func handleFailure(_ error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        // Frame load interrupted (usually a download / media handoff): not a real error
        if ns.domain == "WebKitErrorDomain" && ns.code == 102 { return }

        if let failing = ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL {
            url = failing
        }
        isHome = false
        errorMessage = ns.localizedDescription
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let target = navigationAction.request.url,
           let scheme = target.scheme?.lowercased(),
           !["http", "https", "about", "blob", "data", "file", "javascript"].contains(scheme) {
            // tel:, mailto:, app deep links ... hand over to iOS
            UIApplication.shared.open(target)
            decisionHandler(.cancel)
            return
        }
        // <a download> and similar: let WebKit turn the navigation into a download.
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    /// Main-frame responses the web view cannot display (apk, zip, octet-stream, ...) or that the server marks as
    /// an attachment become WebKit downloads. WebKit continues the SAME request (cookies, referer, POST body,
    /// one-time token), so APK sites with expiring links work like in Safari.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard navigationResponse.isForMainFrame,
              let http = navigationResponse.response as? HTTPURLResponse else {
            decisionHandler(.allow)
            return
        }
        let disposition = (http.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased()
        let isAttachment = disposition.hasPrefix("attachment")
        if isAttachment || !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        adopt(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        adopt(download)
    }

    private func adopt(_ download: WKDownload) {
        // A popup tab that never showed a page (ad redirect -> APK) is useless afterwards: close it.
        let neverShowedPage = webView.backForwardList.currentItem == nil
        handedOffDownload = true
        DownloadManager.shared.webHandler.adopt(download, pageURL: webView.url)
        if neverShowedPage && isSpawned {
            DispatchQueue.main.async { [weak self] in self?.onRequestClose?() }
        }
    }

    // MARK: WKUIDelegate

    /// target=_blank / window.open -> open in a new tab (remembers the opener)
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.request.url != nil {
            onOpenInNewTab?(navigationAction.request)
        }
        return nil
    }
}
