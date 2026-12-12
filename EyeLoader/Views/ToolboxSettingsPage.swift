import SwiftUI
import UIKit

/// Settings > Toolbox: quick switches and one-tap utilities for the player and the browser.
/// Every switch uses the same storage key as its main settings page, so both places always agree.
private enum ToolboxAction: String, Identifiable {
    case cookies, cache, playerReset
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cookies: return "Clear all cookies? You will be signed out of websites."
        case .cache: return "Clear the web cache?"
        case .playerReset: return "Put the player options back to the defaults?"
        }
    }

    var button: String {
        switch self {
        case .cookies: return "Clear Cookies"
        case .cache: return "Clear Cache"
        case .playerReset: return "Reset Player Options"
        }
    }
}

struct ToolboxSettingsPage: View {
    @EnvironmentObject private var userScripts: UserScriptStore

    @AppStorage(BrowserSettings.detectMediaKey) private var detectMedia: Bool = true
    @AppStorage(BrowserSettings.autoplayKey) private var autoplay: Bool = false
    @AppStorage(BrowserSettings.desktopDefaultKey) private var desktopDefault: Bool = false
    @AppStorage(BrowserSettings.blockPopupsKey) private var blockPopups: Bool = true
    @AppStorage(BrowserSettings.hideBannersKey) private var hideBanners: Bool = true

    @State private var confirm: ToolboxAction?
    @State private var info: String?

    var body: some View {
        Form {
            Section {
                Toggle("Detect videos on pages", isOn: $detectMedia)
                Toggle("Allow autoplay", isOn: $autoplay)
                NavigationLink {
                    MediaSettingsPage()
                } label: {
                    Text("More Player & Media Options")
                }
                Button("Reset Player Options") { confirm = .playerReset }
            } header: {
                Text("Player & video")
            } footer: {
                Text("Applies to tabs opened after the change. Reset covers detection, autoplay, Picture in Picture and AirPlay.")
            }

            Section {
                Toggle("Request desktop sites by default", isOn: $desktopDefault)
                Toggle("Block pop-ups & ad redirects", isOn: $blockPopups)
                Toggle("Hide ads & cookie banners", isOn: $hideBanners)
                Toggle("Enable userscripts", isOn: $userScripts.enabled)
                NavigationLink {
                    UserScriptsView()
                } label: {
                    LabeledContent("Manage Userscripts", value: "\(userScripts.scripts.count)")
                }
            } header: {
                Text("Browser")
            } footer: {
                Text("Pop-up and banner changes apply from the next page load.")
            }

            Section {
                Button("Clear Cache", role: .destructive) { confirm = .cache }
                Button("Clear Cookies", role: .destructive) { confirm = .cookies }
            } header: {
                Text("Quick clean-up")
            } footer: {
                Text("Bookmarks, history and downloaded files are kept.")
            }

            Section {
                Button("Open Downloads Folder in Files") { openFilesApp() }
            } header: {
                Text("Files")
            }
        }
        .settingsPage("Toolbox")
        .confirmationDialog(
            confirm?.title ?? "",
            isPresented: Binding(get: { confirm != nil }, set: { shown in if !shown { confirm = nil } }),
            titleVisibility: .visible,
            presenting: confirm
        ) { action in
            Button(action.button, role: action == .playerReset ? nil : .destructive) { perform(action) }
            Button("Cancel", role: .cancel) { }
        }
        .infoAlert($info)
    }

    private func perform(_ action: ToolboxAction) {
        switch action {
        case .cookies:
            BrowserData.clearCookies { info = "Cookies cleared." }
        case .cache:
            BrowserData.clearCache { info = "Cache cleared." }
        case .playerReset:
            let keys = [BrowserSettings.detectMediaKey, BrowserSettings.autoplayKey,
                        BrowserSettings.pictureInPictureKey, BrowserSettings.airPlayKey]
            keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
            info = "Player options reset. They apply to new tabs."
        }
    }

    /// Opens the Files app at this app's Downloads folder.
    private func openFilesApp() {
        let path = DownloadManager.downloadsDir.path
        if let url = URL(string: "shareddocuments://" + path) {
            UIApplication.shared.open(url)
        }
    }
}
