import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var shortcuts: ShortcutStore

    @AppStorage(SearchEngine.storageKey) private var engineRaw: String = SearchEngine.google.rawValue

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

                Section("Browser") {
                    Picker("Search engine", selection: $engineRaw) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(engine.title).tag(engine.rawValue)
                        }
                    }
                    Button("Reset Start Page Shortcuts") { shortcuts.resetToDefaults() }
                    Button("Clear Browsing History", role: .destructive) { history.clear() }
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
        }
    }
}
