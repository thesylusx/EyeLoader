import SwiftUI
import UIKit
import PhotosUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var wallpaper: WallpaperStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var userScripts: UserScriptStore

    @AppStorage(SearchEngine.storageKey) private var engineRaw: String = SearchEngine.google.rawValue
    @AppStorage(DownloadManager.clipboardKey) private var clipboardDetect: Bool = true
    @AppStorage(BrowserSettings.desktopDefaultKey) private var desktopDefault: Bool = false
    @AppStorage(BrowserSettings.saveHistoryKey) private var saveHistory: Bool = true
    @AppStorage(BrowserSettings.blockAutoDownloadsKey) private var blockAutoDownloads: Bool = true

    @State private var pickedItem: PhotosPickerItem?
    @State private var confirmSiteData = false
    @State private var confirmDeleteFiles = false
    @State private var downloadsSize = "-"
    @State private var info: String?

    private var infoBinding: Binding<Bool> {
        Binding(get: { info != nil }, set: { shown in if !shown { info = nil } })
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    ThemeModePicker()
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                        .listRowBackground(Color.clear)
                }

                Section("Start Page") {
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Text("Choose Wallpaper from Photos")
                    }
                    if wallpaper.image != nil {
                        Button("Use Default Wallpaper", role: .destructive) { wallpaper.reset() }
                    }
                    Button("Reset Shortcuts") { shortcuts.resetToDefaults() }
                }

                Section {
                    Picker("Search engine", selection: $engineRaw) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(engine.title).tag(engine.rawValue)
                        }
                    }
                    Toggle("Request desktop sites by default", isOn: $desktopDefault)
                    Toggle("Save browsing history", isOn: $saveHistory)
                } header: {
                    Text("Browser")
                } footer: {
                    Text("Desktop mode can also be switched per tab from the menu. The default applies to tabs opened afterwards.")
                }

                Section {
                    Button("Clear Browsing History", role: .destructive) {
                        history.clear()
                        info = "Browsing history cleared."
                    }
                    Button("Clear Cookies & Site Data", role: .destructive) { confirmSiteData = true }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Clearing site data signs you out of websites.")
                }

                Section {
                    Toggle("Detect download links in clipboard", isOn: $clipboardDetect)
                    Toggle("Block automatic downloads", isOn: $blockAutoDownloads)
                    LabeledContent("Downloaded files", value: downloadsSize)
                    Button("Open Downloads Folder in Files") { openFilesApp() }
                    if downloads.hasFinished {
                        Button("Clear Finished Downloads from List") { downloads.clearFinished() }
                        Button("Delete All Downloaded Files", role: .destructive) { confirmDeleteFiles = true }
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("Block automatic downloads: a page may only start a download shortly after you tap or load an address, so ads and popups cannot download files on their own. Files are saved in the Files app under On My iPhone > EyeLoader > Downloads.")
                }

                Section {
                    Toggle("Enable userscripts", isOn: $userScripts.enabled)
                    NavigationLink {
                        UserScriptsView()
                    } label: {
                        LabeledContent("Manage Userscripts", value: "\(userScripts.scripts.count)")
                    }
                } header: {
                    Text("Userscripts")
                } footer: {
                    Text("Tampermonkey-style scripts for pages you open. Add by pasting code, from a link, or by tapping a .user.js link in the browser.")
                }

                Section("About") {
                    LabeledContent("Version", value: versionText)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { refreshSize() }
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
            .confirmationDialog("Clear cookies, cache and all site data?",
                                isPresented: $confirmSiteData,
                                titleVisibility: .visible) {
                Button("Clear Site Data", role: .destructive) {
                    BrowserData.clearSiteData { info = "Cookies, cache and site data cleared." }
                }
                Button("Cancel", role: .cancel) { }
            }
            .confirmationDialog("Delete every downloaded file from this device?",
                                isPresented: $confirmDeleteFiles,
                                titleVisibility: .visible) {
                Button("Delete All Files", role: .destructive) { deleteAllFiles() }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Done", isPresented: infoBinding) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(info ?? "")
            }
        }
    }

    // MARK: Actions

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
            let size = SettingsView.folderSize(DownloadManager.downloadsDir)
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
