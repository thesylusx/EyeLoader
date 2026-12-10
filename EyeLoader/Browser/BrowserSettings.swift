import Foundation
import WebKit

/// UserDefaults keys + readers for the browser options in Settings.
enum BrowserSettings {
    static let desktopDefaultKey = "eyeloader.desktopDefault"
    static let saveHistoryKey = "eyeloader.saveHistory"
    static let blockAutoDownloadsKey = "eyeloader.blockAutoDownloads"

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
}

/// Website data of the shared web view store (cookies, cache, local storage ...).
enum BrowserData {
    static func clearSiteData(completion: @escaping () -> Void = {}) {
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: Date(timeIntervalSince1970: 0)
        ) {
            DispatchQueue.main.async(execute: completion)
        }
    }
}
