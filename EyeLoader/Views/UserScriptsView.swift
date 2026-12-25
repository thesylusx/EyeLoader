import SwiftUI

/// Settings > Userscripts: list, enable / disable, add (paste or link), edit, delete.
struct UserScriptsView: View {
    @EnvironmentObject private var store: UserScriptStore

    @State private var editing: UserScript?
    @State private var creating = false
    @State private var showImport = false
    @State private var importText = ""
    @State private var message: String?

    private var messageBinding: Binding<Bool> {
        Binding(get: { message != nil }, set: { shown in if !shown { message = nil } })
    }

    var body: some View {
        List {
            Section {
                Toggle("Enable userscripts", isOn: $store.enabled)
            } footer: {
                Text("Scripts run in the main frame of matching pages and apply from the next page load. Understood header keys: @name, @match, @include, @exclude, @run-at (document-start / document-end). Available helpers: GM_addStyle, GM_getValue, GM_setValue, GM_deleteValue, GM_log, unsafeWindow. Other GM_ APIs (for example GM_xmlhttpRequest) are not available. A script without @match runs on every page.")
            }
            .novaRows()

            Section("Scripts") {
                if store.scripts.isEmpty {
                    Text("No scripts yet. Add one with +, or tap a .user.js link (for example the Install button on Greasy Fork) in the browser.")
                        .font(Theme.Typo.subheadline)
                        .foregroundColor(Theme.textSecondary)
                }
                ForEach(store.scripts) { script in
                    row(script)
                }
                .onDelete { store.remove(at: $0) }
            }
            .novaRows()
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Userscripts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        creating = true
                    } label: {
                        Label("Paste / Write Script", systemImage: "doc.text")
                    }
                    Button {
                        showImport = true
                    } label: {
                        Label("Import from Link", systemImage: "link")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editing) { script in
            UserScriptEditor(script: script)
        }
        .sheet(isPresented: $creating) {
            UserScriptEditor(script: nil)
        }
        .alert("Import Userscript", isPresented: $showImport) {
            TextField("https://.../script.user.js", text: $importText)
            Button("Import") { runImport() }
            Button("Cancel", role: .cancel) { importText = "" }
        } message: {
            Text("Direct link to a .user.js file.")
        }
        .alert("Userscripts", isPresented: messageBinding) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(message ?? "")
        }
    }

    private func row(_ script: UserScript) -> some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                editing = script
            } label: {
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(script.name)
                        .font(Theme.Typo.subheadlineStrong)
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    Text(script.scopeText)
                        .font(Theme.Typo.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { script.enabled },
                set: { store.setEnabled(script.id, $0) }
            ))
            .labelsHidden()
        }
    }

    private func runImport() {
        var text = importText.trimmingCharacters(in: .whitespacesAndNewlines)
        importText = ""
        guard !text.isEmpty else { return }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text) else {
            message = "That does not look like a valid link."
            return
        }
        Task {
            do {
                let script = try await store.install(from: url)
                await MainActor.run { message = "Added: \(script.name)" }
            } catch {
                await MainActor.run { message = "Could not import the script. Check the link and your connection." }
            }
        }
    }
}

/// Paste / edit the source of one script.
struct UserScriptEditor: View {
    @EnvironmentObject private var store: UserScriptStore
    @Environment(\.dismiss) private var dismiss

    private let original: UserScript?
    @State private var name: String
    @State private var code: String

    init(script: UserScript?) {
        original = script
        _name = State(initialValue: script?.name ?? "")
        _code = State(initialValue: script?.code ?? "")
    }

    private var canSave: Bool {
        !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Space.m) {
                TextField("Name (optional, taken from @name)", text: $name)
                    .font(Theme.Typo.body)
                    .foregroundColor(Theme.textPrimary)
                    .tint(Theme.accent)
                    .padding(.horizontal, Theme.Space.m)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(Theme.surface))

                TextEditor(text: $code)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
                    .tint(Theme.accent)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .scrollContentBackground(.hidden)
                    .padding(Theme.Space.s)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
            }
            .padding(Theme.Space.l)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(original == nil ? "New Userscript" : "Edit Userscript")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        if var script = original {
            let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            script.code = code
            script.name = typed.isEmpty ? (script.headerName ?? "Userscript") : typed
            store.update(script)
        } else {
            store.add(code: code, name: name)
        }
        dismiss()
    }
}
