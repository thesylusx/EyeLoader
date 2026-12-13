import Foundation
import Combine
import WebKit
import CryptoKit

/// Network-level ad / tracker blocking for every tab (Settings > Ad Blocking).
///
/// A WKContentRuleList blocks sub-resource requests (scripts, images, frames' media, XHR ...) to known ad
/// servers BEFORE they leave the web view. Main-frame navigations are never blocked by the rule list, so downloads,
/// sign-ins, payment returns and the page itself keep working; the download engine, notifications and the media
/// player use their own URLSession / native code and are not touched by it.
///
/// Rules = built-in list + pop-up / redirect networks + the user's own domains; an optional "allowed sites" rule
/// switches blocking off on those pages. The compiled list is cached by WebKit (identifier = hash of the rules),
/// rebuilt only when the settings change, and applied to open tabs from their next page load (see `BrowserManager`).
///
/// DNS: a web view cannot use an app-specific DNS server on iOS, so DNS-level filtering (Cloudflare Gateway,
/// AdGuard DNS, DoH profile) stays a system setting and simply works underneath this list.
final class AdBlocker: ObservableObject {
    static let shared = AdBlocker()

    static let enabledKey = "eyeloader.adBlock"
    static let customKey = "eyeloader.adBlock.custom"
    static let exemptKey = "eyeloader.adBlock.exempt"
    private static let idPrefix = "eyeloader.adblock."

    /// Compiled rules for the current settings (nil = blocking off or not ready yet).
    @Published private(set) var ruleList: WKContentRuleList?

    private var currentID: String?
    private var started = false
    private var cancellable: AnyCancellable?

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Starts watching the settings and builds the first rule list. Safe to call more than once.
    func start() {
        guard !started else { return }
        started = true
        cancellable = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
        refresh()
    }

    /// Rebuilds the rule list when the settings produce different rules (no-op otherwise).
    func refresh() {
        guard Self.isEnabled else {
            currentID = nil
            if ruleList != nil { ruleList = nil }
            return
        }
        let defaults = UserDefaults.standard
        let custom = Self.domains(from: defaults.string(forKey: Self.customKey) ?? "")
        let exempt = Self.domains(from: defaults.string(forKey: Self.exemptKey) ?? "")
        guard let json = Self.rulesJSON(custom: custom, exempt: exempt) else { return }
        let id = Self.idPrefix + Self.digest(json)
        guard id != currentID, let store = WKContentRuleListStore.default() else { return }
        currentID = id

        store.lookUpContentRuleList(forIdentifier: id) { [weak self] cached, _ in
            if let cached = cached {
                DispatchQueue.main.async { self?.finish(cached, id: id, store: store) }
                return
            }
            store.compileContentRuleList(forIdentifier: id, encodedContentRuleList: json) { list, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if let list = list {
                        self.finish(list, id: id, store: store)
                    } else {
                        NSLog("EyeLoader ad blocker: rule compile failed: \(String(describing: error))")
                        if self.currentID == id { self.currentID = nil }
                    }
                }
            }
        }
    }

    private func finish(_ list: WKContentRuleList, id: String, store: WKContentRuleListStore) {
        // A newer settings change may have replaced this build while it was compiling.
        guard currentID == id else { return }
        ruleList = list
        // Drop lists compiled for older settings.
        store.getAvailableContentRuleListIdentifiers { ids in
            for old in ids ?? [] where old.hasPrefix(Self.idPrefix) && old != id {
                store.removeContentRuleList(forIdentifier: old) { _ in }
            }
        }
    }

    // MARK: Rules

    /// Everything except main-frame documents, so a page you navigate to is never blocked.
    private static let resourceTypes = ["image", "style-sheet", "script", "font", "raw", "svg-document", "media", "popup"]

    private static func rulesJSON(custom: [String], exempt: [String]) -> String? {
        var rules: [[String: Any]] = []
        for domain in Set(builtIn + redirectNetworks + custom).sorted() {
            let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
            rules.append([
                "trigger": [
                    "url-filter": "^[^:]+://+([^:/]+\\.)?" + escaped + "[:/]",
                    "resource-type": resourceTypes
                ],
                "action": ["type": "block"]
            ])
        }
        let allowed = Array(Set(exempt)).sorted()
        if !allowed.isEmpty {
            // Last rule wins: on these pages everything above is ignored.
            rules.append([
                "trigger": ["url-filter": ".*", "if-domain": allowed.map { "*" + $0 }],
                "action": ["type": "ignore-previous-rules"]
            ])
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Domain lists (Settings)

    /// "https://www.Ads.Example.com/path" -> "ads.example.com"; nil when it is not a plain domain.
    static func normalize(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = s.range(of: "://") { s = String(s[scheme.upperBound...]) }
        if let end = s.firstIndex(where: { "/?#".contains($0) }) { s = String(s[..<end]) }
        if let colon = s.firstIndex(of: ":") { s = String(s[..<colon]) }
        while s.hasPrefix("*.") { s.removeFirst(2) }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        guard s.contains("."), !s.hasPrefix("."), !s.hasSuffix("."), !s.contains(".."),
              s.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }) else { return nil }
        return s
    }

    /// One domain per line (commas / spaces also split) -> clean, de-duplicated list in the saved order.
    static func domains(from text: String) -> [String] {
        var seen = Set<String>()
        return text.components(separatedBy: CharacterSet(charactersIn: "\n,; "))
            .compactMap { normalize($0) }
            .filter { seen.insert($0).inserted }
    }

    // MARK: Pop-up / redirect networks

    /// Pure pop-under / push / redirect ad networks (registrable domains). Besides blocking their requests, a tab
    /// is never sent to them and a new tab is never opened to them (see `BrowserTab` and `PageGuard`).
    static let redirectNetworks: [String] = [
        "popads.net", "popcash.net", "propellerads.com", "propellerclick.com", "adsterra.com",
        "exoclick.com", "exosrv.com", "exdynsrv.com", "realsrv.com", "magsrv.com",
        "juicyads.com", "trafficjunky.net", "trafficfactory.biz", "clickadu.com", "hilltopads.net",
        "onclickads.com", "adcash.com", "ad-maven.com", "admaven.com", "monetag.com",
        "richpush.co", "pushame.com", "mondiad.com", "tsyndicate.com", "oclasrv.com",
        "pemsrv.com", "adsco.re", "profitablecpmrate.com", "effectivegatecpm.com",
        "highperformanceformat.com", "plugrush.com", "ero-advertising.com", "clickaine.com",
        "adspyglass.com", "trafficstars.com"
    ]

    private static let redirectSet = Set(redirectNetworks)

    /// true when the address belongs to a pop-up / redirect ad network.
    static func isRedirectNetwork(_ url: URL) -> Bool {
        guard let host = url.host else { return false }
        return redirectSet.contains(PageGuard.site(host))
    }

    /// Well-known ad servers and ad networks (requests to them are blocked on every page).
    /// CDNs, video hosts, sign-in and payment domains are deliberately NOT in here.
    private static let builtIn: [String] = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "pagead2.googlesyndication.com", "2mdn.net", "adsafeprotected.com", "moatads.com",
        "amazon-adsystem.com", "adnxs.com", "adsrvr.org", "adform.net", "advertising.com",
        "criteo.com", "criteo.net", "rubiconproject.com", "pubmatic.com", "openx.net",
        "casalemedia.com", "indexww.com", "smartadserver.com", "serving-sys.com", "bidswitch.net",
        "contextweb.com", "lijit.com", "sharethrough.com", "teads.tv", "yieldmo.com",
        "33across.com", "undertone.com", "zedo.com", "media.net", "adroll.com",
        "taboola.com", "outbrain.com", "mgid.com", "revcontent.com", "adskeeper.com",
        "a-ads.com", "coinzilla.com", "bidvertiser.com",
        "syndication.exdynsrv.com", "googletagservices.com", "adtng.com", "adtelligent.com",
        "scorecardresearch.com", "quantserve.com", "krxd.net", "demdex.net", "bluekai.com",
        "adsymptotic.com", "360yield.com", "smaato.net", "inmobi.com", "applovin.com",
        "unityads.unity3d.com", "adcolony.com", "vungle.com", "mopub.com", "chartboost.com",
        "ads.yahoo.com", "ads.twitter.com", "ads-api.twitter.com", "analytics.tiktok.com",
        "ads.linkedin.com", "pixel.facebook.com", "an.facebook.com"
    ]
}
