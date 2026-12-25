import SwiftUI
import UIKit
import PhotosUI

// MARK: - General

struct GeneralSettingsPage: View {
    @AppStorage(SearchEngine.storageKey) private var engineRaw: String = SearchEngine.google.rawValue
    @AppStorage(BrowserSettings.desktopDefaultKey) private var desktopDefault: Bool = false
    @AppStorage(BrowserSettings.userAgentPresetKey) private var userAgentRaw: String = UserAgentPreset.safari.rawValue

    var body: some View {
        Form {
            Section("Appearance") {
                ThemeModePicker()
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker("Search engine", selection: $engineRaw) {
                    ForEach(SearchEngine.allCases) { engine in
                        Text(engine.title).tag(engine.rawValue)
                    }
                }
                Toggle("Request desktop sites by default", isOn: $desktopDefault)
            } header: {
                Text("Browsing")
            } footer: {
                Text("Desktop mode can also be switched per tab from the browser menu. The default applies to tabs opened afterwards.")
            }
            .novaRows()

            Section {
                Picker("User-Agent", selection: $userAgentRaw) {
                    ForEach(UserAgentPreset.allCases) { preset in
                        Text(preset.title).tag(preset.rawValue)
                    }
                }
            } header: {
                Text("User-Agent")
            } footer: {
                Text("Applies to new tabs. Chrome and Firefox profiles only change the User-Agent; pages are still rendered by WebKit, not by another browser engine. Desktop Mode overrides the selected mobile profile for that tab.")
            }
            .novaRows()
        }
        .settingsPage("General")
    }
}

// MARK: - Start page

struct StartPageSettingsPage: View {
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var wallpaper: WallpaperStore

    @State private var pickedItem: PhotosPickerItem?
    @State private var info: String?

    var body: some View {
        Form {
            Section {
                PhotosPicker(selection: $pickedItem, matching: .images) {
                    Text("Choose Wallpaper from Photos")
                }
                if wallpaper.image != nil {
                    Button("Use Default Wallpaper", role: .destructive) { wallpaper.reset() }
                }
            } header: {
                Text("Wallpaper")
            } footer: {
                Text("The photo is shown behind the search bar on the start page.")
            }
            .novaRows()

            Section {
                Button("Reset Shortcuts") {
                    shortcuts.resetToDefaults()
                    info = "Shortcuts are back to the default list."
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Add a shortcut with the + tile on the start page.")
            }
            .novaRows()
        }
        .settingsPage("Start Page")
        .onChange(of: pickedItem) { item in
            guard let item = item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    if let data = data { wallpaper.set(data: data) }
                    pickedItem = nil
                }
            }
        }
        .infoAlert($info)
    }
}

// MARK: - Player / media

struct MediaSettingsPage: View {
    @AppStorage(BrowserSettings.detectMediaKey) private var detectMedia: Bool = true
    @AppStorage(BrowserSettings.autoplayKey) private var autoplay: Bool = false
    @AppStorage(BrowserSettings.pictureInPictureKey) private var pip: Bool = true
    @AppStorage(BrowserSettings.airPlayKey) private var airPlay: Bool = true

    var body: some View {
        Form {
            Section {
                Toggle("Detect videos on pages", isOn: $detectMedia)
            } header: {
                Text("Video detection")
            } footer: {
                Text("Shows a download button next to the address bar when the page plays a video or audio file or an HLS (.m3u8) stream. Takes effect on the next page load. Streams hidden behind blob: players, DRM or DASH (.mpd) cannot be saved.")
            }
            .novaRows()

            Section {
                Toggle("Allow autoplay", isOn: $autoplay)
                Toggle("Picture in Picture", isOn: $pip)
                Toggle("AirPlay", isOn: $airPlay)
            } header: {
                Text("Web videos")
            } footer: {
                Text("Applies to tabs opened after the change. Autoplay off means a video starts only when you tap play. Videos you open in the NovaSurf player use its own controls: speed, subtitles, brightness / volume swipes and a remembered position.")
            }
            .novaRows()
        }
        .settingsPage("Player & Media")
    }
}

// MARK: - Privacy & data

private enum PrivacyAction: String, Identifiable {
    case cookies, cache, siteData, everything
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cookies: return "Clear all cookies? You will be signed out of websites."
        case .cache: return "Clear the web cache?"
        case .siteData: return "Clear cookies, cache and all site data?"
        case .everything: return "Clear browsing history and all site data?"
        }
    }

    var button: String {
        switch self {
        case .cookies: return "Clear Cookies"
        case .cache: return "Clear Cache"
        case .siteData: return "Clear Site Data"
        case .everything: return "Clear Everything"
        }
    }
}

/// History and cleaning only. Pop-up / banner switches live under Ad Blocking.
struct PrivacySettingsPage: View {
    @EnvironmentObject private var history: HistoryStore
    @AppStorage(BrowserSettings.saveHistoryKey) private var saveHistory: Bool = true
    @AppStorage(BrowserSettings.preferHTTPSKey) private var preferHTTPS: Bool = false

    @State private var confirm: PrivacyAction?
    @State private var info: String?

    var body: some View {
        Form {
            Section {
                Toggle("Save browsing history", isOn: $saveHistory)
                Button("Clear Browsing History", role: .destructive) {
                    history.clear()
                    info = "Browsing history cleared."
                }
            } header: {
                Text("History")
            } footer: {
                Text("With history off, visited pages are no longer added to the History list.")
            }
            .novaRows()

            Section {
                Toggle("Prefer HTTPS", isOn: $preferHTTPS)
            } header: {
                Text("Connection security")
            } footer: {
                Text("Upgrades top-level HTTP page loads to HTTPS. HTTP-only sites may fail to load; turn this off for those sites. NovaSurf never silently downgrades an HTTPS failure to HTTP. This does not replace a phishing-protection service.")
            }
            .novaRows()

            Section {
                Button("Clear Cookies", role: .destructive) { confirm = .cookies }
                Button("Clear Cache", role: .destructive) { confirm = .cache }
                Button("Clear All Site Data", role: .destructive) { confirm = .siteData }
            } header: {
                Text("Cookies & site data")
            } footer: {
                Text("Site data covers cookies, cache and local storage. Bookmarks and downloaded files are kept.")
            }
            .novaRows()

            Section {
                Button("Clear History and Site Data", role: .destructive) { confirm = .everything }
            }
            .novaRows()
        }
        .settingsPage("Privacy & Data")
        .confirmationDialog(
            confirm?.title ?? "",
            isPresented: Binding(get: { confirm != nil }, set: { shown in if !shown { confirm = nil } }),
            titleVisibility: .visible,
            presenting: confirm
        ) { action in
            Button(action.button, role: .destructive) { perform(action) }
            Button("Cancel", role: .cancel) { }
        }
        .infoAlert($info)
    }

    private func perform(_ action: PrivacyAction) {
        switch action {
        case .cookies:
            BrowserData.clearCookies { info = "Cookies cleared." }
        case .cache:
            BrowserData.clearCache { info = "Cache cleared." }
        case .siteData:
            BrowserData.clearSiteData { info = "Cookies, cache and site data cleared." }
        case .everything:
            history.clear()
            BrowserData.clearSiteData { info = "History and site data cleared." }
        }
    }
}

// MARK: - Downloads

struct DownloadsSettingsPage: View {
    @EnvironmentObject private var downloads: DownloadManager
    @AppStorage(DownloadManager.clipboardKey) private var clipboardDetect: Bool = true
    @AppStorage(BrowserSettings.blockAutoDownloadsKey) private var blockAutoDownloads: Bool = true

    @State private var confirmDeleteFiles = false
    @State private var downloadsSize = "-"
    @State private var info: String?

    var body: some View {
        Form {
            Section {
                Toggle("Detect download links in clipboard", isOn: $clipboardDetect)
                Toggle("Block automatic downloads", isOn: $blockAutoDownloads)
            } header: {
                Text("Behaviour")
            } footer: {
                Text("Block automatic downloads: a page may only start a download shortly after you tap or load an address, so ads and popups cannot download files on their own.")
            }
            .novaRows()

            DownloadNotificationsSection()

            Section {
                LabeledContent("Downloaded files", value: downloadsSize)
                Button("Open Downloads Folder in Files") { openFilesApp() }
                if downloads.hasFinished {
                    Button("Clear Finished Downloads from List") {
                        downloads.clearFinished()
                        info = "Finished downloads removed from the list. Files are kept."
                    }
                    Button("Delete All Downloaded Files", role: .destructive) { confirmDeleteFiles = true }
                }
            } header: {
                Text("Storage")
            } footer: {
                Text("Files are saved in the Files app under On My iPhone > NovaSurf > Downloads.")
            }
            .novaRows()
        }
        .settingsPage("Downloads")
        .onAppear { refreshSize() }
        .confirmationDialog("Delete every downloaded file from this device?",
                            isPresented: $confirmDeleteFiles,
                            titleVisibility: .visible) {
            Button("Delete All Files", role: .destructive) { deleteAllFiles() }
            Button("Cancel", role: .cancel) { }
        }
        .infoAlert($info)
    }

    private func deleteAllFiles() {
        for item in downloads.items where item.status == .completed {
            downloads.remove(item.id, deleteFile: true)
        }
        refreshSize()
        info = "Downloaded files deleted."
    }

    /// Opens the Files app at this app's Downloads folder.
    private func openFilesApp() {
        let path = DownloadManager.downloadsDir.path
        if let url = URL(string: "shareddocuments://" + path) {
            UIApplication.shared.open(url)
        }
    }

    private func refreshSize() {
        DispatchQueue.global(qos: .utility).async {
            let size = DownloadsSettingsPage.folderSize(DownloadManager.downloadsDir)
            DispatchQueue.main.async { downloadsSize = DownloadFormat.bytes(size) }
        }
    }

    private static func folderSize(_ folder: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: folder,
                                                          includingPropertiesForKeys: [.fileSizeKey],
                                                          options: [.skipsHiddenFiles]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }
}

// MARK: - Userscripts

struct UserscriptsSettingsPage: View {
    @EnvironmentObject private var userScripts: UserScriptStore

    var body: some View {
        Form {
            Section {
                Toggle("Enable userscripts", isOn: $userScripts.enabled)
            } footer: {
                Text("Master switch. Scripts apply from the next page load.")
            }
            .novaRows()

            Section {
                NavigationLink {
                    UserScriptsView()
                } label: {
                    LabeledContent("Manage Userscripts", value: "\(userScripts.scripts.count)")
                }
            } footer: {
                Text("Add scripts by pasting code, from a link, or by tapping a .user.js link in the browser (an install prompt appears).")
            }
            .novaRows()
        }
        .settingsPage("Userscripts")
    }
}

// MARK: - About

struct AboutSettingsPage: View {
    @State private var confirmReset = false
    @State private var info: String?

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    NovaLogoMark(size: 72)
                    Text("NovaSurf")
                        .font(Theme.Typo.title)
                        .foregroundColor(Theme.textPrimary)
                    Text("A personal power browser for iPhone")
                        .font(Theme.Typo.footnote)
                        .foregroundColor(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section {
                LabeledContent("Version", value: AppInfo.versionText)
            }
            .novaRows()

            Section {
                Button("Reset Settings", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Puts every switch and the search engine back to the defaults. Bookmarks, history, userscripts, shortcuts and downloads are not touched.")
            }
            .novaRows()
        }
        .settingsPage("About")
        .confirmationDialog("Reset all settings to the defaults?",
                            isPresented: $confirmReset,
                            titleVisibility: .visible) {
            Button("Reset Settings", role: .destructive) { resetSettings() }
            Button("Cancel", role: .cancel) { }
        }
        .infoAlert($info)
    }

    private func resetSettings() {
        let defaults = UserDefaults.standard
        let keys = BrowserSettings.resettableKeys + [SearchEngine.storageKey, DownloadManager.clipboardKey, DownloadNotifier.enabledKey]
        keys.forEach { defaults.removeObject(forKey: $0) }
        info = "Settings reset. Media options apply to new tabs."
    }
}
