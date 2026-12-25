import SwiftUI

/// Menu > Site: settings for the current website only (desktop site, page zoom, JavaScript, pop-up guard, ad blocking).
/// Changes that need a fresh page load are applied by reloading the page when this sheet closes.
struct SiteSettingsSheet: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject private var store = SiteSettingsStore.shared
    @AppStorage(AdBlocker.exemptKey) private var exemptText: String = ""
    @Environment(\.dismiss) private var dismiss
    @State private var needsReload = false

    private static let zoomSteps = [50, 75, 90, 100, 110, 125, 150, 175, 200, 250, 300]

    private enum Choice: String, CaseIterable, Identifiable {
        case standard = "Default"
        case on = "On"
        case off = "Off"
        var id: String { rawValue }
    }

    private var host: String? { tab.url?.host }
    private var origin: String? { tab.url.flatMap { SiteSettingsStore.originKey(for: $0) } }
    private var site: String? { host.map { PageGuard.site($0) } }

    private var adExempt: Bool {
        guard let site = site else { return false }
        return AdBlocker.domains(from: exemptText).contains(site)
    }

    private var hasChanges: Bool {
        guard let host = host else { return false }
        return store.settings(for: host) != nil || adExempt || origin.map { !store.mediaPermissions(forOrigin: $0).isDefault } == true
    }

    var body: some View {
        NavigationStack {
            Form {
                if let site = site {
                    Section {
                        Text(site).font(.headline)
                    } footer: {
                        Text("Applies to this site and its subdomains.")
                    }

                    Section {
                        choiceRow("Desktop site", \.desktop)
                        Picker("Page zoom", selection: zoomBinding) {
                            ForEach(Self.zoomSteps, id: \.self) { Text("\($0)%").tag($0) }
                        }
                    } header: {
                        Text("Display")
                    } footer: {
                        Text("Default for Desktop site follows the Desktop button in the menu and Settings > General. Page zoom enlarges the whole page, text included.")
                    }

                    Section {
                        TextField("Custom User-Agent", text: userAgentBinding, axis: .vertical)
                            .lineLimit(2...4)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("User-Agent")
                    } footer: {
                        Text("Leave blank to use the preset in Settings > General. Desktop Mode overrides this value. The page reloads when you close this sheet.")
                    }

                    Section {
                        Toggle("JavaScript", isOn: javaScriptBinding)
                        choiceRow("Pop-up guard", \.popupGuard)
                        Toggle("Ad blocking", isOn: adBlockBinding)
                    } header: {
                        Text("Protection")
                    } footer: {
                        Text("Without JavaScript most modern pages stop working; it suits plain reading pages. Pop-up guard Default follows Settings > Ad Blocking. The page reloads when you close this sheet.")
                    }

                    Section {
                        permissionRow("Camera", keyPath: \\.camera)
                        permissionRow("Microphone", keyPath: \\.microphone)
                        if #available(iOS 27.0, *) {
                            permissionRow("Location", keyPath: \\.location)
                        } else {
                            LabeledContent("Location", value: "System prompt")
                        }
                    } header: {
                        Text("Device permissions")
                    } footer: {
                        Text("Camera and microphone apply to this exact website origin (including scheme and port). Location can be controlled per site on iOS 27 and later; earlier iOS versions use WebKit's system prompt. iOS may still require system-level access.")
                    }

                    Section {
                        Button("Reset this site", role: .destructive) { reset() }
                            .disabled(!hasChanges)
                    }
                } else {
                    Section {
                        Text("Open a web page first.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Site settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onDisappear {
            if needsReload { tab.reload() }
        }
    }

    // MARK: Rows

    private func permissionRow(_ title: String,
                               keyPath: WritableKeyPath<SiteMediaPermissions, SitePermissionSetting>) -> some View {
        Picker(title, selection: mediaPermissionBinding(keyPath)) {
            ForEach(SitePermissionSetting.allCases, id: \\.self) { choice in
                Text(choice.title).tag(choice)
            }
        }
    }

    private func mediaPermissionBinding(
        _ keyPath: WritableKeyPath<SiteMediaPermissions, SitePermissionSetting>
    ) -> Binding<SitePermissionSetting> {
        Binding(
            get: {
                guard let origin = origin else { return .ask }
                return store.mediaPermissions(forOrigin: origin)[keyPath: keyPath]
            },
            set: { value in
                guard let origin = origin else { return }
                store.updateMediaPermissions(forOrigin: origin) { $0[keyPath: keyPath] = value }
            }
        )
    }

    private func choiceRow(_ title: String, _ keyPath: WritableKeyPath<SiteSettings, Bool?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            Picker(title, selection: choice(keyPath)) {
                ForEach(Choice.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .padding(.vertical, 2)
    }

    private func choice(_ keyPath: WritableKeyPath<SiteSettings, Bool?>) -> Binding<Choice> {
        Binding(
            get: {
                guard let host = host, let value = store.settings(for: host)?[keyPath: keyPath] else { return .standard }
                return value ? .on : .off
            },
            set: { new in
                mutate { $0[keyPath: keyPath] = (new == .standard) ? nil : (new == .on) }
                needsReload = true
            }
        )
    }

    private var zoomBinding: Binding<Int> {
        Binding(
            get: { host.flatMap { store.settings(for: $0)?.zoom } ?? 100 },
            set: { value in
                mutate { $0.zoom = (value == 100) ? nil : value }
                tab.applySitePageZoom()
            }
        )
    }

    private var userAgentBinding: Binding<String> {
        Binding(
            get: { host.flatMap { store.settings(for: $0)?.userAgent } ?? "" },
            set: { rawValue in
                let trimmed = String(rawValue.prefix(512)).trimmingCharacters(in: .whitespacesAndNewlines)
                mutate { $0.userAgent = trimmed.isEmpty ? nil : trimmed }
                needsReload = true
            }
        )
    }

    private var javaScriptBinding: Binding<Bool> {
        Binding(
            get: { host.flatMap { store.settings(for: $0)?.javaScript } ?? true },
            set: { on in
                mutate { $0.javaScript = on ? nil : false }
                needsReload = true
            }
        )
    }

    private var adBlockBinding: Binding<Bool> {
        Binding(
            get: { !adExempt },
            set: { on in
                guard let site = site else { return }
                var list = AdBlocker.domains(from: exemptText)
                list.removeAll { $0 == site }
                if !on { list.append(site) }
                exemptText = list.joined(separator: "\n")
                needsReload = true
            }
        )
    }

    // MARK: Actions

    private func mutate(_ change: (inout SiteSettings) -> Void) {
        guard let host = host else { return }
        store.update(host: host, change)
    }

    private func reset() {
        guard let host = host else { return }
        store.reset(host: host)
        if let origin = origin { store.resetMediaPermissions(forOrigin: origin) }
        let site = PageGuard.site(host)
        var list = AdBlocker.domains(from: exemptText)
        list.removeAll { $0 == site }
        exemptText = list.joined(separator: "\n")
        tab.applySitePageZoom()
        needsReload = true
    }
}
