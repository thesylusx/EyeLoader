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

    var onVisit: ((String, URL) -> Void)?
    var onOpenInNewTab: ((URLRequest) -> Void)?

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

    var backEnabled: Bool { isHome ? (url != nil) : canGoBack }
    var forwardEnabled: Bool { !isHome && canGoForward }

    func load(_ url: URL) {
        errorMessage = nil
        isHome = false
        webView.load(URLRequest(url: url))
    }

    func goBack() {
        if isHome {
            if url != nil { isHome = false }
        } else if webView.canGoBack {
            webView.goBack()
        }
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
        decisionHandler(.allow)
    }

    /// M3 download hook: main-frame responses the web view cannot display (zip, apk, octet-stream, ...)
    /// or that the server marks as an attachment go to the download engine instead of the page.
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
            handOffDownload(http)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    private func handOffDownload(_ response: HTTPURLResponse) {
        guard let url = response.url else { return }
        var name: String?
        if let suggested = response.suggestedFilename, suggested != "Unknown" { name = suggested }
        let referer = webView.url
        let store = webView.configuration.websiteDataStore.httpCookieStore
        // Same user agent + cookies as the page, so login-protected downloads keep working.
        webView.evaluateJavaScript("navigator.userAgent") { result, _ in
            store.getAllCookies { cookies in
                DownloadManager.shared.enqueue(url: url,
                                               suggestedName: name,
                                               referer: referer,
                                               userAgent: result as? String,
                                               cookies: cookies)
            }
        }
    }

    // MARK: WKUIDelegate

    /// target=_blank / window.open -> open in a new tab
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
