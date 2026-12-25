import SwiftUI
import WebKit

/// Settings that belong to one website (and its subdomains), set from menu > Site.
/// nil = follow the global / tab setting.
struct SiteSettings: Codable, Equatable {
    /// true / false = always desktop / mobile site, nil = follow the Desktop button and Settings > General.
    var desktop: Bool?
    /// Page zoom in percent (50...300); nil = 100.
    var zoom: Int?
    /// false = page JavaScript off on this site; nil = on.
    var javaScript: Bool?
    /// true / false = pop-up guard always on / off here; nil = follow Settings > Ad Blocking.
    var popupGuard: Bool?
    /// Optional site-specific User-Agent. Empty / nil follows the global preset.
    var userAgent: String?

    var isEmpty: Bool {
        desktop == nil && zoom == nil && javaScript == nil && popupGuard == nil && userAgent == nil
    }
}

/// Per-site media permission choice. Ask delegates to WebKit's native permission prompt.
enum SitePermissionSetting: String, Codable, CaseIterable {
    case ask
    case allow
    case block

    var title: String {
        switch self {
        case .ask: return "Ask"
        case .allow: return "Allow"
        case .block: return "Block"
        }
    }
}

/// Camera and microphone choices are stored by exact web origin, not registrable domain.
struct SiteMediaPermissions: Codable, Equatable {
    var camera: SitePermissionSetting = .ask
    var microphone: SitePermissionSetting = .ask
    var location: SitePermissionSetting = .ask

    var isDefault: Bool { camera == .ask && microphone == .ask && location == .ask }
}

/// Saved per-site settings, keyed by the site's registrable domain (m.example.com and www.example.com share
/// the settings of example.com). Ad blocking per site uses the "Allowed sites" list of Settings > Ad Blocking.
final class SiteSettingsStore: ObservableObject {
    static let shared = SiteSettingsStore()
    private static let key = "eyeloader.siteSettings"
    private static let mediaPermissionsKey = "novasurf.siteMediaPermissions"

    @Published private(set) var sites: [String: SiteSettings]
    @Published private(set) var mediaPermissionsByOrigin: [String: SiteMediaPermissions]

    private init() {
        sites = Persistence.load([String: SiteSettings].self, key: Self.key) ?? [:]
        mediaPermissionsByOrigin = Persistence.load([String: SiteMediaPermissions].self, key: Self.mediaPermissionsKey) ?? [:]
    }

    /// Stable origin key: scheme + host + effective port. Permissions never bleed across ports or HTTP/HTTPS.
    static func originKey(scheme: String, host: String, port: Int) -> String {
        "\\(scheme.lowercased())://\\(host.lowercased()):\\(port)"
    }

    static func originKey(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? (scheme == "https" ? 443 : 80)
        return originKey(scheme: scheme, host: host, port: port)
    }

    func mediaPermissions(forOrigin origin: String) -> SiteMediaPermissions {
        mediaPermissionsByOrigin[origin] ?? SiteMediaPermissions()
    }

    func updateMediaPermissions(forOrigin origin: String, _ change: (inout SiteMediaPermissions) -> Void) {
        var value = mediaPermissionsByOrigin[origin] ?? SiteMediaPermissions()
        change(&value)
        mediaPermissionsByOrigin[origin] = value.isDefault ? nil : value
        Persistence.save(mediaPermissionsByOrigin, key: Self.mediaPermissionsKey)
    }

    func resetMediaPermissions(forOrigin origin: String) {
        guard mediaPermissionsByOrigin[origin] != nil else { return }
        mediaPermissionsByOrigin[origin] = nil
        Persistence.save(mediaPermissionsByOrigin, key: Self.mediaPermissionsKey)
    }

    func settings(for host: String) -> SiteSettings? {
        sites[PageGuard.site(host)]
    }

    func update(host: String, _ change: (inout SiteSettings) -> Void) {
        let key = PageGuard.site(host)
        var value = sites[key] ?? SiteSettings()
        change(&value)
        sites[key] = value.isEmpty ? nil : value
        Persistence.save(sites, key: Self.key)
    }

    func reset(host: String) {
        let key = PageGuard.site(host)
        guard sites[key] != nil else { return }
        sites[key] = nil
        Persistence.save(sites, key: Self.key)
    }

    /// The menu's Desktop button was used on a site that has its own desktop setting: keep them in step.
    func noteDesktopToggle(host: String, desktop: Bool) {
        let key = PageGuard.site(host)
        guard var value = sites[key], value.desktop != nil else { return }
        value.desktop = desktop
        sites[key] = value
        Persistence.save(sites, key: Self.key)
    }
}

extension BrowserTab {
    /// Called for every navigation decision: sets desktop / mobile content mode and page JavaScript, and the
    /// pop-up guard for the page about to load (main-frame navigations only; frames inside a page follow it).
    func applySiteSettings(to preferences: WKWebpagePreferences, for action: WKNavigationAction) {
        var desktop = desktopMode
        let isMain = action.targetFrame?.isMainFrame ?? true
        if isMain, let host = action.request.url?.host {
            let site = SiteSettingsStore.shared.settings(for: host)
            if let wanted = site?.desktop { desktop = wanted }
            preferences.allowsContentJavaScript = site?.javaScript ?? true
            siteOverridePopup = site?.popupGuard
            applyUserAgent(forHost: host, desktopOverride: desktop)
            refreshScriptsIfNeeded()
        }
        preferences.preferredContentMode = desktop ? .desktop : .mobile
    }

    /// Page zoom of the current page's site (100% when it has none). Called when a page commits and from the sheet.
    func applySitePageZoom() {
        guard let host = webView.url?.host ?? url?.host else { return }
        let percent = SiteSettingsStore.shared.settings(for: host)?.zoom ?? 100
        let value = CGFloat(percent) / 100
        if abs(webView.pageZoom - value) > 0.001 { webView.pageZoom = value }
    }
}
