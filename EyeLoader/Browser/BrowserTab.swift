import SwiftUI
import UIKit
import WebKit

/// Remembers when (and where) the user last touched a page or loaded an address. Page downloads are only
/// accepted shortly after such an action, so ads / trackers cannot start downloads on their own while the
/// user just browses. The tap position also tells the fly-to-downloads animation where to start.
final class UserGestureClock {
    static let shared = UserGestureClock()
    private(set) var last = Date.distantPast
    private(set) var lastPoint: CGPoint?

    func touch(at point: CGPoint? = nil) {
        last = Date()
        lastPoint = point
    }

    /// Screen position of the last tap, if it happened within `seconds`.
    func recentPoint(within seconds: TimeInterval) -> CGPoint? {
        guard Date().timeIntervalSince(last) < seconds else { return nil }
        return lastPoint
    }

    /// true when the user tapped the page or loaded an address within `seconds` (ignores the download setting).
    func touchedWithin(_ seconds: TimeInterval) -> Bool {
        Date().timeIntervalSince(last) < seconds
    }

    /// Download sites often show a countdown before the file starts, so the window is generous.
    /// Settings > Downloads > "Block automatic downloads" off = always allowed.
    var isRecent: Bool {
        guard BrowserSettings.blockAutoDownloads else { return true }
        return Date().timeIntervalSince(last) < 45
    }
}

/// One browser tab = one WKWebView + its observable state.
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
    let id = UUID()
    let webView: WKWebView
    /// Video / audio / streams found on the current page (feeds the download sheet).
    let detector: MediaDetector
    /// Addresses the userscript sent through the `eyeLoaderUrlLog` handler (see UrlLog.swift).
    let urlLog: UrlLogStore

    @Published private(set) var title: String = "New Tab"
    /// Pinned tabs stay at the front of the tab list and are protected from close actions.
    @Published var isPinned = false
    @Published private(set) var url: URL?
    @Published private(set) var isLoading = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    /// true = the start page (shortcuts grid) is shown above the web view
    @Published var isHome = true
    @Published var errorMessage: String?
    /// Per-tab "request desktop site" (starts from Settings > General).
    @Published private(set) var desktopMode = false
    /// Per-tab force-dark filter for pages (menu > Dark page).
    @Published private(set) var forceDark = false
    /// Number of media entries detected on the page (drives the address-bar download button).
    @Published private(set) var mediaCount = 0
    /// Number of addresses in the userscript URL log (badge of the menu tile).
    @Published private(set) var urlLogCount = 0

    /// A video is playing in some frame of the page (drives the "Video is playing" bar, see WebPlayerBridge.swift).
    @Published var isVideoPlaying = false
    @Published var mediaBarHidden = false
    @Published var isCSSVideoFullscreen = false
    @Published var isCSSVideoRotated = false
    @Published var cssFullscreenExpandRequest = 0
    @Published var cssCurrentTime: Double = 0
    @Published var cssDuration: Double = 0
    @Published var cssPaused: Bool = true
    @Published var cssMuted: Bool = false
    /// Interface orientation to restore after the WebView's CSS fullscreen presentation ends.
    var cssFullscreenEntryOrientation: UIInterfaceOrientationMask?
    /// Set when the page's video should open in the custom player (shown by the tab's screen).
    @Published var playRequest: StreamPlayRequest?
    var playingFrames: [String: WKFrameInfo] = [:]
    /// Frame whose video was handed to the custom player. Kept so the hold / resume reaches it even after its
    /// "playing" state ended (see InlineVideoSync.swift).
    var playerSourceFrame: WKFrameInfo?
    /// A custom-player request is being prepared: a second open request is ignored meanwhile.
    var isOpeningPlayer = false

    /// One retained native player per tab; kept after fullscreen dismissal for same-stream reopen.
    private var keptPlayer: (requestID: UUID, model: MediaPlayerModel)?

    func playerModel(for request: StreamPlayRequest) -> MediaPlayerModel {
        if let kept = keptPlayer, kept.requestID == request.id { return kept.model }

        let model: MediaPlayerModel
        if let old = keptPlayer?.model, old.matches(url: request.url, headers: request.headers) {
            model = old
        } else {
            keptPlayer?.model.stop(deactivateAudioSession: false)
            model = MediaPlayerModel(url: request.url, headers: request.headers,
                                     startAt: request.startAt, restoresSavedPosition: false)
        }
        keptPlayer = (request.id, model)
        return model
    }

    func releasePlayerModel() {
        keptPlayer?.model.stop(deactivateAudioSession: false)
        keptPlayer = nil
    }

    /// Tab that opened this one (link with target=_blank, window.open, ad popup). Back / edge-swipe on the
    /// first page of a spawned tab closes it and returns to the parent.
    var parentID: UUID?
    /// A page download was handed to WebKit from this tab: do not stop its web view when the tab closes.
    var handedOffDownload = false
    /// Pop-up guard override of the site being loaded (see SiteSettings.swift); nil = follow Settings.
    var siteOverridePopup: Bool?

    var onVisit: ((String, URL) -> Void)?
    var onOpenInNewTab: ((URLRequest) -> Void)?
    var onRequestClose: (() -> Void)?
    /// A tapped link points to a .user.js file: offer to install it instead of showing the source.
    var onUserScriptLink: ((URL) -> Void)?

    private var observers: [NSKeyValueObservation] = []
    private var userScripts: [WKUserScript] = []
    /// Preset captured when this tab is created; desktop mode temporarily overrides it.
    private let userAgentPreset = BrowserSettings.userAgentPreset
    /// Which PageGuard scripts the web view currently holds (re-checked when a navigation starts).
    private var appliedPopupGuard = false
    private var appliedCleanup = false
    /// Page of a tab restored after a relaunch; loaded lazily (see `resumeRestoredIfNeeded`).
    private var pendingRestoreURL: URL?

    /// Pop-up guard wanted for the next page: the site's own setting, else Settings > Ad Blocking.
    private var popupGuardWanted: Bool { siteOverridePopup ?? BrowserSettings.blockPopups }

    /// Rebuilds the page scripts when the pop-up guard / banner cleanup wanted for the next page differs from the
    /// ones the web view holds (Settings switch or per-site override).
    func refreshScriptsIfNeeded() {
        if appliedPopupGuard != popupGuardWanted || appliedCleanup != BrowserSettings.hideBanners {
            rebuildScripts()
        }
    }

    private static let darkCSS = "html{filter:invert(1) hue-rotate(180deg)!important;background:#fff!important}img,picture,video,canvas{filter:invert(1) hue-rotate(180deg)!important}"
    private static let darkSource = "(function(){var id='__eyeloader_dark';if(document.getElementById(id))return;var s=document.createElement('style');s.id=id;s.textContent='\(BrowserTab.darkCSS)';(document.head||document.documentElement).appendChild(s);})();"
    private static let undarkSource = "(function(){var e=document.getElementById('__eyeloader_dark');if(e)e.remove();})();"
    private static let darkScript = WKUserScript(source: BrowserTab.darkSource, injectionTime: .atDocumentStart, forMainFrameOnly: true)

    override init() {
        let config = WKWebViewConfiguration()
        // Autoplay / Picture in Picture / AirPlay come from Settings > Player & Media (read per new tab).
        BrowserSettings.configureMedia(config)
        // Safari-like user agent so sites serve normal mobile pages
        config.applicationNameForUserAgent = "Version/17.0 Mobile/15E148 Safari/604.1"

        // Page script -> native: detected videos / streams arrive through this handler.
        let detector = MediaDetector()
        config.userContentController.add(MediaMessageProxy(detector), name: MediaDetector.handlerName)
        self.detector = detector

        // Userscript -> native: window.webkit.messageHandlers.eyeLoaderUrlLog.postMessage(url | {url} | {urls: [...]}).
        // The proxy holds the store weakly, so the web view never keeps the tab alive.
        let urlLog = UrlLogStore()
        config.userContentController.add(UrlLogMessageProxy(urlLog), name: UrlLogStore.handlerName)
        self.urlLog = urlLog

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        // Page video fullscreen / playing state -> native (opens the custom player, see WebPlayerBridge.swift).
        webView.configuration.userContentController.add(PlayerMessageProxy(self), name: WebPlayerHook.handlerName)
        webView.configuration.userContentController.add(CSSFullscreenMessageProxy(self), name: "novasurfFS")

        desktopMode = BrowserSettings.desktopByDefault
        applyUserAgent()

        detector.onCountChange = { [weak self] count in self?.mediaCount = count }
        urlLog.onCountChange = { [weak self] count in self?.urlLogCount = count }
        detector.titleProvider = { [weak self] in self?.title ?? "" }
        detector.contextProvider = { [weak self] done in
            guard let self = self else {
                done(MediaRequestContext(referer: nil, userAgent: nil, cookies: []))
                return
            }
            self.requestContext(done)
        }

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        // Native find bar (same one Safari uses), shown by menu > Find.
        webView.isFindInteractionEnabled = true

        // Real finger taps on the page mark "the user did something" (see UserGestureClock).
        let tap = UITapGestureRecognizer(target: self, action: #selector(userTouched(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        webView.addGestureRecognizer(tap)

        observe()
        rebuildScripts()
    }

    deinit {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: UrlLogStore.handlerName)
        webView.configuration.userContentController.removeScriptMessageHandler(forName: WebPlayerHook.handlerName)
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "novasurfFS")
    }

    @objc private func userTouched(_ recognizer: UITapGestureRecognizer) {
        UserGestureClock.shared.touch(at: recognizer.location(in: nil))
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    // MARK: Navigation state

    var isSpawned: Bool { parentID != nil }

    /// Spawned tabs can always go back: with no history left, back closes the tab.
    var backEnabled: Bool { (isHome ? (url != nil) : canGoBack) || isSpawned }
    var forwardEnabled: Bool { !isHome && canGoForward }

    func load(_ url: URL) {
        UserGestureClock.shared.touch()
        pendingRestoreURL = nil
        errorMessage = nil
        isHome = false
        webView.load(URLRequest(url: url))
    }

    /// Fills in a tab from the saved session without loading anything. `startOnHome` keeps the clean start page
    /// on top (the page opens with one back-tap); otherwise the page loads when the tab is first switched to.
    func restore(url: URL, title: String, startOnHome: Bool) {
        self.url = url
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmed.isEmpty ? (url.host ?? "New Tab") : trimmed
        pendingRestoreURL = url
        isHome = startOnHome
    }

    /// Loads the restored page now. Deliberately does NOT touch `UserGestureClock`, so the automatic
    /// download / redirect guards stay as strict as for any background load.
    func resumeRestoredIfNeeded() {
        guard let target = pendingRestoreURL else { return }
        pendingRestoreURL = nil
        errorMessage = nil
        isHome = false
        webView.load(URLRequest(url: target))
    }

    func goBack() {
        if isHome {
            if url != nil {
                isHome = false
                resumeRestoredIfNeeded()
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
        UserGestureClock.shared.touch()
        pendingRestoreURL = nil
        errorMessage = nil
        if webView.url == nil, let url = url {
            webView.load(URLRequest(url: url))
        } else {
            webView.reload()
        }
    }

    // MARK: Menu features

    /// Switches between mobile and desktop site and reloads the page so the change shows.
    func toggleDesktopMode() {
        desktopMode.toggle()
        applyUserAgent(forHost: url?.host)
        // A site with its own desktop setting follows the button (otherwise the button would do nothing there).
        if let host = url?.host { SiteSettingsStore.shared.noteDesktopToggle(host: host, desktop: desktopMode) }
        if !isHome && url != nil { reload() }
    }

    /// Desktop Mode takes priority; otherwise a site-specific custom string wins over the global preset.
    func applyUserAgent(forHost host: String? = nil, desktopOverride: Bool? = nil) {
        if desktopOverride ?? desktopMode {
            webView.customUserAgent = UserAgentPreset.desktopSafari.userAgent
            return
        }
        if let host = host ?? url?.host,
           let custom = SiteSettingsStore.shared.settings(for: host)?.userAgent?
                .trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            webView.customUserAgent = custom
            return
        }
        webView.customUserAgent = userAgentPreset.userAgent
    }

    /// Force-dark filter: applied right now and to every following page load of this tab.
    func toggleForceDark() {
        forceDark.toggle()
        rebuildScripts()
        webView.evaluateJavaScript(forceDark ? Self.darkSource : Self.undarkSource, completionHandler: nil)
    }

    /// Extracts readable article text from the current page for the native Reader view.
    func extractReaderArticle(completion: @escaping (ReaderArticle?) -> Void) {
        guard !isHome, url?.scheme?.hasPrefix("http") == true else {
            completion(nil)
            return
        }

        let sourceURL = url
        let script = """
        (() => {
            const root = document.querySelector('article') || document.querySelector('[role="main"]') || document.querySelector('main') || document.body;
            if (!root) return null;
            const clone = root.cloneNode(true);
            clone.querySelectorAll('script,style,noscript,nav,header,footer,aside,form,button,input,textarea,select,iframe,svg,canvas,[hidden],[aria-hidden="true"],[role="navigation"],[role="banner"],[role="complementary"]').forEach(node => node.remove());
            const paragraphs = Array.from(clone.querySelectorAll('h1,h2,h3,p,blockquote,li'))
                .map(node => (node.innerText || node.textContent || '').replace(/\\s+/g, ' ').trim())
                .filter(text => text.length >= 28)
                .filter((text, index, all) => all.indexOf(text) === index)
                .slice(0, 250);
            const title = (document.querySelector('h1')?.textContent || document.title || location.hostname).trim();
            return { title, paragraphs };
        })();
        """

        webView.evaluateJavaScript(script) { [weak self] result, error in
            guard let self = self,
                  self.url == sourceURL,
                  error == nil,
                  let payload = result as? [String: Any],
                  let paragraphs = payload["paragraphs"] as? [String],
                  !paragraphs.isEmpty else {
                completion(nil)
                return
            }

            let title = (payload["title"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = title.flatMap { $0.isEmpty ? nil : $0 } ?? sourceURL?.host ?? "Reader"
            let article = ReaderArticle(
                title: resolvedTitle,
                paragraphs: paragraphs,
                sourceURL: sourceURL
            )
            DispatchQueue.main.async {
                completion(article)
            }
        }
    }

    /// Native find-in-page bar above the keyboard.
    func showFindBar() {
        guard !isHome else { return }
        webView.becomeFirstResponder()
        webView.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    /// Userscripts compiled by UserScriptStore (empty array = none).
    func setUserScripts(_ scripts: [WKUserScript]) {
        userScripts = scripts
        rebuildScripts()
    }

    private func rebuildScripts() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        appliedPopupGuard = popupGuardWanted
        appliedCleanup = BrowserSettings.hideBanners
        if appliedPopupGuard { controller.addUserScript(PageGuard.popupScript) }
        if appliedCleanup { controller.addUserScript(PageGuard.cleanScript) }
        if BrowserSettings.detectMedia {
            controller.addUserScript(MediaDetector.script)
            controller.addUserScript(MediaSniffer.script)
        }
        if WebPlayerHook.isEnabled { controller.addUserScript(WebPlayerHook.script) }
        // Remembers the image under the finger for the long-press menu (see LinkMenu.swift).
        controller.addUserScript(LinkMenuHook.script)
        if forceDark { controller.addUserScript(Self.darkScript) }
        userScripts.forEach { controller.addUserScript($0) }
    }

    /// Referer / User-Agent / cookies of this tab, for requests the app makes itself (playlists, segments, sizes).
    func requestContext(_ done: @escaping (MediaRequestContext) -> Void) {
        let page = webView.url
        webView.evaluateJavaScript("navigator.userAgent") { [weak self] result, _ in
            let agent = result as? String
            guard let self = self else {
                done(MediaRequestContext(referer: page, userAgent: agent, cookies: []))
                return
            }
            self.webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                done(MediaRequestContext(referer: page, userAgent: agent, cookies: cookies))
            }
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
        // Settings > Privacy & Data switches (and the site's own pop-up setting) apply from the next page load,
        // also in tabs that are already open.
        refreshScriptsIfNeeded()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        isHome = false
        errorMessage = nil
        // A new page: forget the media of the previous one.
        detector.reset()
        releasePlayerModel()
        resetPlayerState()
        // Per-site page zoom (back to 100% on sites without one).
        applySitePageZoom()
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

    /// The web content process was killed (memory pressure, usually while a video plays): reload instead of
    /// leaving a blank page.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView.url != nil { webView.reload() }
    }

    private func handleFailure(_ error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        // WebKitError 102 = frame load interrupted by a policy change (for example, a download).
        // WebKitError 204 = plug-in handled load: WebKit has taken over media playback. This is an
        // expected media handoff, not a failed page navigation; showing ErrorPageView here hides the page
        // and makes the video appear to disappear when the native/custom player is dismissed.
        if ns.domain == "WebKitErrorDomain" && (ns.code == 102 || ns.code == 204) { return }

        if let failing = ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL {
            url = failing
        }
        isHome = false
        errorMessage = ns.localizedDescription
    }

    /// An iframe (ad frame) tried to send the whole tab to another site without any tap: ad redirect. Only that
    /// case is blocked. Redirects of the page itself (link shorteners with a countdown, sign-in callbacks, payment
    /// returns) and anything to sign-in / payment / share sites are never touched.
    private func isAdFrameRedirect(_ action: WKNavigationAction) -> Bool {
        guard popupGuardWanted,
              action.navigationType == .other,
              action.targetFrame?.isMainFrame == true,
              !action.sourceFrame.isMainFrame,
              !UserGestureClock.shared.touchedWithin(3),
              let target = action.request.url,
              let targetHost = target.host,
              let pageHost = webView.url?.host else { return false }
        if PageGuard.site(targetHost) == PageGuard.site(pageHost) { return false }
        return !PageGuard.isTrusted(target)
    }

    /// A script (window.open / target=_blank without a tap) opened a window on its own: ad pop-up. Tapped links,
    /// pop-ups of the same site and sign-in / payment / share sites open normally.
    private func isUnwantedPopup(_ action: WKNavigationAction) -> Bool {
        guard popupGuardWanted,
              action.navigationType == .other,
              !UserGestureClock.shared.touchedWithin(8) else { return false }
        // about:blank and other address-less windows are how pop-up ads start before they navigate.
        guard let target = action.request.url, let host = target.host else { return true }
        if let pageHost = webView.url?.host, PageGuard.site(host) == PageGuard.site(pageHost) { return false }
        return !PageGuard.isTrusted(target)
    }

    /// Preferences variant: also sets mobile / desktop content mode (and per-site JavaScript / pop-up guard,
    /// see SiteSettings.swift) for every navigation of this tab.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        applySiteSettings(to: preferences, for: navigationAction)

        // Apply HTTPS preference and campaign-parameter cleanup only to main-frame GET navigations.
        // POST bodies and WebKit-managed downloads stay untouched because their URLs may carry one-time tokens.
        if !navigationAction.shouldPerformDownload,
           navigationAction.targetFrame?.isMainFrame == true,
           (navigationAction.request.httpMethod ?? "GET").uppercased() == "GET",
           let originalURL = navigationAction.request.url,
           let scheme = originalURL.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            let secureURL = BrowserSettings.preferHTTPS
                ? (BrowserSettings.httpsURL(for: originalURL) ?? originalURL)
                : originalURL
            let cleanedURL = TrackingProtection.clean(secureURL)
            if cleanedURL != originalURL {
                var cleanedRequest = navigationAction.request
                cleanedRequest.url = cleanedURL
                decisionHandler(.cancel, preferences)
                DispatchQueue.main.async {
                    webView.load(cleanedRequest)
                }
                return
            }
        }

        if let target = navigationAction.request.url,
           let scheme = target.scheme?.lowercased(),
           !["http", "https", "about", "blob", "data", "file", "javascript"].contains(scheme) {
            // tel:, mailto:, app deep links ... hand over to iOS (only after a tap: pages cannot launch apps on their own)
            if navigationAction.navigationType == .other,
               navigationAction.targetFrame?.isMainFrame != true || !UserGestureClock.shared.touchedWithin(8),
               popupGuardWanted {
                decisionHandler(.cancel, preferences)
                return
            }
            UIApplication.shared.open(target)
            decisionHandler(.cancel, preferences)
            return
        }
        // Ad frame redirecting the whole tab without a tap: drop it (see isAdFrameRedirect).
        if isAdFrameRedirect(navigationAction) {
            DispatchQueue.main.async { DownloadManager.shared.showToast("Blocked an ad redirect") }
            decisionHandler(.cancel, preferences)
            return
        }
        // Tapped link to a userscript (Greasy Fork "Install" ...): offer to install instead of showing the source.
        if navigationAction.navigationType == .linkActivated,
           let target = navigationAction.request.url,
           target.path.lowercased().hasSuffix(".user.js") {
            onUserScriptLink?(target)
            decisionHandler(.cancel, preferences)
            return
        }
        // <a download> and similar: let WebKit turn the navigation into a download, but only after a user action.
        if navigationAction.shouldPerformDownload {
            if UserGestureClock.shared.isRecent {
                decisionHandler(.download, preferences)
            } else {
                blockAutoDownload(announce: true)
                decisionHandler(.cancel, preferences)
            }
            return
        }
        decisionHandler(.allow, preferences)
    }

    /// Main-frame responses the web view cannot display (apk, zip, octet-stream, ...) or that the server marks as
    /// an attachment become WebKit downloads. WebKit continues the SAME request (cookies, referer, POST body,
    /// one-time token), so APK sites with expiring links work like in Safari.
    /// Guards: empty responses (ad / tracker redirects) are dropped, and nothing is downloaded unless the user
    /// touched the page or loaded an address shortly before.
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
            if navigationResponse.response.expectedContentLength == 0 {
                // Zero-byte answer: nothing worth saving.
                blockAutoDownload(announce: false)
                decisionHandler(.cancel)
            } else if UserGestureClock.shared.isRecent {
                decisionHandler(.download)
            } else {
                blockAutoDownload(announce: true)
                decisionHandler(.cancel)
            }
            return
        }
        decisionHandler(.allow)
    }

    /// A download nobody asked for was dropped. A popup tab that never showed a page closes itself.
    private func blockAutoDownload(announce: Bool) {
        if announce {
            DispatchQueue.main.async { DownloadManager.shared.showToast("Blocked an automatic download") }
        }
        if isSpawned && webView.backForwardList.currentItem == nil {
            DispatchQueue.main.async { [weak self] in self?.onRequestClose?() }
        }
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

    /// target=_blank / window.open -> open in a new tab (remembers the opener). Windows a script opens without any
    /// tap are ad pop-ups and are dropped (see isUnwantedPopup).
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if isUnwantedPopup(navigationAction) {
            DispatchQueue.main.async { DownloadManager.shared.showToast("Blocked a pop-up") }
            return nil
        }
        if navigationAction.request.url != nil {
            onOpenInNewTab?(navigationAction.request)
        }
        return nil
    }

    /// Geolocation follows the same exact-origin rule as camera and microphone.
    @available(iOS 27.0, *)
    func webView(_ webView: WKWebView,
                 requestGeolocationPermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        guard frame.isMainFrame,
              let pageURL = webView.url,
              let pageOrigin = SiteSettingsStore.originKey(for: pageURL) else {
            decisionHandler(.deny)
            return
        }

        let requestedOrigin = SiteSettingsStore.originKey(
            scheme: origin.protocol,
            host: origin.host,
            port: origin.port
        )
        guard requestedOrigin == pageOrigin else {
            decisionHandler(.deny)
            return
        }

        switch SiteSettingsStore.shared.mediaPermissions(forOrigin: requestedOrigin).location {
        case .allow:
            decisionHandler(.grant)
        case .block:
            decisionHandler(.deny)
        case .ask:
            decisionHandler(.prompt)
        }
    }

    /// Camera and microphone are permissioned per exact origin. Third-party iframe requests are denied
    /// so an embedded origin cannot inherit the top-level site's permission.
    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        guard frame.isMainFrame,
              let pageURL = webView.url,
              let pageOrigin = SiteSettingsStore.originKey(for: pageURL) else {
            decisionHandler(.deny)
            return
        }

        let requestedOrigin = SiteSettingsStore.originKey(
            scheme: origin.protocol,
            host: origin.host,
            port: origin.port
        )
        guard requestedOrigin == pageOrigin else {
            decisionHandler(.deny)
            return
        }

        let saved = SiteSettingsStore.shared.mediaPermissions(forOrigin: requestedOrigin)
        let choices: [SitePermissionSetting]
        switch type {
        case .camera:
            choices = [saved.camera]
        case .microphone:
            choices = [saved.microphone]
        case .cameraAndMicrophone:
            choices = [saved.camera, saved.microphone]
        @unknown default:
            decisionHandler(.deny)
            return
        }

        if choices.contains(.block) {
            decisionHandler(.deny)
        } else if choices.allSatisfy({ $0 == .allow }) {
            decisionHandler(.grant)
        } else {
            decisionHandler(.prompt)
        }
    }
}
