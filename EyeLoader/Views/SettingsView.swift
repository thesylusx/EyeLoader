import SwiftUI
import PhotosUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var wallpaper: WallpaperStore
    @EnvironmentObject private var downloads: DownloadManager

    @AppStorage(SearchEngine.storageKey) private var engineRaw: String = SearchEngine.google.rawValue
    @AppStorage(DownloadManager.clipboardKey) private var clipboardDetect: Bool = true
    @State private var pickedItem: PhotosPickerItem?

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

                Section("Browser") {
                    Picker("Search engine", selection: $engineRaw) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(engine.title).tag(engine.rawValue)
                        }
                    }
                    Button("Clear Browsing History", role: .destructive) { history.clear() }
                }

                Section {
                    Toggle("Detect download links in clipboard", isOn: $clipboardDetect)
                    if downloads.hasFinished {
                        Button("Clear Finished Downloads from List") { downloads.clearFinished() }
                    }
                } header: {
                    Text("Downloads")
                } footer: {
                    Text("Files are saved in the Files app under On My iPhone > EyeLoader > Downloads.")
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
        }
    }
}
