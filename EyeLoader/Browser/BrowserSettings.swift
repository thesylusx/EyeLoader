import Foundation
import WebKit

/// User-Agent profiles change the identity string sent to websites; rendering remains WebKit.
enum UserAgentPreset: String, CaseIterable, Identifiable {
    case safari, chromeIOS, firefoxIOS, desktopSafari

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safari: return "Default Safari"
        case .chromeIOS: return "Chrome on iOS"
        case .firefoxIOS: return "Firefox on iOS"
        case .desktopSafari: return "Desktop Safari"
        }
    }

    /// nil lets WKWebView use its built-in Safari-like User-Agent.
    var userAgent: String? {
        switch self {
        case .safari:
            return nil
        case .chromeIOS:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/150.0.0.0 Mobile/15E148 Safari/604.1"
        case .firefoxIOS:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/150.0 Mobile/15E148 Safari/605.1.15"
        case .desktopSafari:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        }
    }

    /// A per-tab desktop request takes precedence over a mobile preset.
    func userAgent(desktopMode: Bool) -> String? {
        desktopMode ? UserAgentPreset.desktopSafari.userAgent : userAgent
    }
}

/// UserDefaults keys + readers for the browser options in Settings.
enum BrowserSettings {
    static let desktopDefaultKey = "eyeloader.desktopDefault"
    static let userAgentPresetKey = "eyeloader.userAgentPreset"
    static let saveHistoryKey = "eyeloader.saveHistory"
    static let blockAutoDownloadsKey = "eyeloader.blockAutoDownloads"
    static let autoplayKey = "eyeloader.mediaAutoplay"
    static let pictureInPictureKey = "eyeloader.mediaPiP"
    static let airPlayKey = "eyeloader.mediaAirPlay"
    static let detectMediaKey = "eyeloader.detectMedia"
    static let blockPopupsKey = "eyeloader.blockPopups"
    static let hideBannersKey = "eyeloader.hideBanners"
    static let preferHTTPSKey = "novasurf.preferHTTPS"

    /// Keys restored to their defaults by Settings > About > Reset Settings.
    /// (The ad blocker's own domain lists are user data and are kept; only its switch is reset.)
    static let resettableKeys = [
        desktopDefaultKey, saveHistoryKey, blockAutoDownloadsKey,
        autoplayKey, pictureInPictureKey, airPlayKey, detectMediaKey,
        blockPopupsKey, hideBannersKey, preferHTTPSKey, userAgentPresetKey, AdBlocker.enabledKey
    ]

    /// Upgrade top-level HTTP GET navigations to HTTPS when enabled. There is no automatic HTTP downgrade.
    static var preferHTTPS: Bool {
        UserDefaults.standard.bool(forKey: preferHTTPSKey)
    }

    /// Returns the HTTPS form of an HTTP URL. An explicit port 80 is removed; custom ports are preserved.
    static func httpsURL(for url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "http" else { return nil }
        components.scheme = "https"
        if components.port == 80 { components.port = nil }
        return components.url
    }

    /// User-Agent profile selected for new tabs (default: Safari).
    static var userAgentPreset: UserAgentPreset {
        UserDefaults.standard.string(forKey: userAgentPresetKey)
            .flatMap(UserAgentPreset.init(rawValue:)) ?? .safari
    }

    /// New tabs start in desktop mode.
    static var desktopByDefault: Bool {
        UserDefaults.standard.bool(forKey: desktopDefaultKey)
    }

    /// Visited pages are written to History (default on).
    static var saveHistory: Bool {
        UserDefaults.standard.object(forKey: saveHistoryKey) as? Bool ?? true
    }

    /// Page downloads only start after a tap / typed address (default on).
    static var blockAutoDownloads: Bool {
        UserDefaults.standard.object(forKey: blockAutoDownloadsKey) as? Bool ?? true
    }

    /// Pop-ups and ad-frame redirects are blocked (default on). See PageGuard.
    static var blockPopups: Bool {
        UserDefaults.standard.object(forKey: blockPopupsKey) as? Bool ?? true
    }

    /// Ad slots and cookie banners are hidden (default on). See PageGuard.
    static var hideBanners: Bool {
        UserDefaults.standard.object(forKey: hideBannersKey) as? Bool ?? true
    }

    /// Videos may start by themselves (default off: a tap is needed).
    static var autoplay: Bool {
        UserDefaults.standard.bool(forKey: autoplayKey)
    }

    /// Picture in Picture for web videos (default on).
    static var pictureInPicture: Bool {
        UserDefaults.standard.object(forKey: pictureInPictureKey) as? Bool ?? true
    }

    /// AirPlay for web videos (default on).
    static var airPlay: Bool {
        UserDefaults.standard.object(forKey: airPlayKey) as? Bool ?? true
    }

    /// Look for playable videos / streams on pages and offer them for download (default on).
    static var detectMedia: Bool {
        UserDefaults.standard.object(forKey: detectMediaKey) as? Bool ?? true
    }

    /// Media options of a new web view. Read when a tab is created, so changes apply to tabs opened afterwards.
    static func configureMedia(_ config: WKWebViewConfiguration) {
        // Use WebKit's native iPhone video presentation instead of forcing every video inline.
        config.allowsInlineMediaPlayback = false
        config.allowsPictureInPictureMediaPlayback = pictureInPicture
        config.allowsAirPlayForMediaPlayback = airPlay
        config.mediaTypesRequiringUserActionForPlayback = autoplay ? [] : .all
    }
}

/// Website data of the shared web view store (cookies, cache, local storage ...).
enum BrowserData {
    static func clearSiteData(completion: @escaping () -> Void = {}) {
        remove(WKWebsiteDataStore.allWebsiteDataTypes(), completion: completion)
    }

    static func clearCookies(completion: @escaping () -> Void = {}) {
        remove([WKWebsiteDataTypeCookies], completion: completion)
    }

    static func clearCache(completion: @escaping () -> Void = {}) {
        remove([WKWebsiteDataTypeDiskCache,
                WKWebsiteDataTypeMemoryCache,
                WKWebsiteDataTypeOfflineWebApplicationCache], completion: completion)
    }

    private static func remove(_ types: Set<String>, completion: @escaping () -> Void) {
        WKWebsiteDataStore.default().removeData(
            ofTypes: types,
            modifiedSince: Date(timeIntervalSince1970: 0)
        ) {
            DispatchQueue.main.async(execute: completion)
        }
    }
}
