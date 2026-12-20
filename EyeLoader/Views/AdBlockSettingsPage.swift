import SwiftUI

/// Settings > Ad Blocking: master switch, filter lists (EasyList, OISD ...), pop-ups & banners, own blocked domains,
/// allowed sites. Domain lists are stored as text (one per line) so @AppStorage can hold them; `AdBlocker` reads them back.
struct AdBlockSettingsPage: View {
    @AppStorage(AdBlocker.enabledKey) private var enabled: Bool = true
    @AppStorage(AdBlocker.customKey) private var customText: String = ""
    @AppStorage(AdBlocker.exemptKey) private var exemptText: String = ""
    @AppStorage(BrowserSettings.blockPopupsKey) private var blockPopups: Bool = true
    @AppStorage(BrowserSettings.hideBannersKey) private var hideBanners: Bool = true
    @AppStorage(AdFilterStore.hideSlotsKey) private var hideSlots: Bool = true
    @AppStorage(AdFilterStore.autoUpdateKey) private var autoUpdate: Bool = true
    @AppStorage(AdFilterStore.customKey) private var customListsText: String = ""
    @ObservedObject private var lists = AdFilterStore.shared

    @State private var newBlocked = ""
    @State private var newAllowed = ""
    @State private var newListURL = ""
    @State private var info: String?

    private var blocked: [String] { AdBlocker.domains(from: customText) }
    private var allowed: [String] { AdBlocker.domains(from: exemptText) }
    private var busy: Bool { !lists.updating.isEmpty }

    var body: some View {
        Form {
            Section {
                Toggle("Block ads & trackers", isOn: $enabled)
            } header: {
                Text("Network blocking")
            } footer: {
                Text("Requests from pages to well-known ad and tracker servers are cancelled before they load. Pages you open, downloads, sign-ins and videos are not blocked. Applies from the next page load.")
            }
            .novaRows()

            Section {
                ForEach(AdFilterStore.builtInLists) { listRow($0) }
                ForEach(AdFilterStore.customLists()) { listRow($0) }
                    .onDelete { removeCustomLists(at: $0) }
                Toggle("Hide ad slots on pages", isOn: $hideSlots)
                Toggle("Update lists weekly", isOn: $autoUpdate)
                Button {
                    lists.updateAll()
                } label: {
                    HStack {
                        Text(busy ? "Updating…" : "Update now")
                        if busy {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(busy)
            } header: {
                Text("Filter lists")
            } footer: {
                Text("Ready-made lists are downloaded once and checked again every week. Only requests from other sites are blocked, so a site's own files keep loading. The first rebuild of a big list can take a minute; it applies from the next page load.")
            }
            .novaRows()
            .disabled(!enabled)

            Section {
                domainField("https://example.com/list.txt", text: $newListURL, action: addList)
            } header: {
                Text("Add your own list")
            } footer: {
                Text("An https link to an EasyList-style file, a hosts file or a plain domain list. Swipe left on a custom list above to remove it.")
            }
            .novaRows()
            .disabled(!enabled)

            Section {
                Toggle("Block pop-ups & ad redirects", isOn: $blockPopups)
                Toggle("Hide ads & cookie banners", isOn: $hideBanners)
            } header: {
                Text("Pop-ups & banners")
            } footer: {
                Text("Pop-ups: a page may open a new tab only right after you tap, one per tap; sign-in, payment and share pop-ups are always allowed, and ad frames cannot redirect the tab on their own. Banners: well-known cookie / consent bars and ad slots are hidden; nothing is clicked and no cookies are changed. Applies from the next page load.")
            }
            .novaRows()

            Section {
                ForEach(blocked, id: \.self) { Text($0) }
                    .onDelete { offsets in
                        var list = blocked
                        list.remove(atOffsets: offsets)
                        customText = list.joined(separator: "\n")
                    }
                domainField("ads.example.com", text: $newBlocked, action: addBlocked)
            } header: {
                Text("Your blocked domains")
            } footer: {
                Text("Add a domain to block it and all its subdomains. Swipe left on a row to remove it.")
            }
            .novaRows()
            .disabled(!enabled)

            Section {
                ForEach(allowed, id: \.self) { Text($0) }
                    .onDelete { offsets in
                        var list = allowed
                        list.remove(atOffsets: offsets)
                        exemptText = list.joined(separator: "\n")
                    }
                domainField("example.com", text: $newAllowed, action: addAllowed)
            } header: {
                Text("Allowed sites")
            } footer: {
                Text("Blocking is switched off on these sites and their subdomains. Use it when a site breaks.")
            }
            .novaRows()
            .disabled(!enabled)
        }
        .settingsPage("Ad Blocking")
        .infoAlert($info)
    }

    // MARK: Filter lists

    private func listRow(_ list: AdFilterList) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(list.title, isOn: Binding(
                get: { AdFilterStore.isEnabled(list) },
                set: { lists.setEnabled(list, $0) }
            ))
            Text(subtitle(for: list))
                .font(Theme.Typo.footnote)
                .foregroundColor(Theme.textSecondary)
        }
    }

    private func subtitle(for list: AdFilterList) -> String {
        if lists.updating.contains(list.id) { return "Downloading…" }
        if let error = lists.errors[list.id] { return "Failed: " + error }
        if let s = lists.status[list.id] {
            var parts: [String] = []
            if s.domains > 0 { parts.append("\(s.domains) domains") }
            if s.selectors > 0 { parts.append("\(s.selectors) page rules") }
            parts.append("updated " + RelativeDateTimeFormatter().localizedString(for: s.updated, relativeTo: Date()))
            return parts.joined(separator: " · ")
        }
        return list.detail
    }

    private func removeCustomLists(at offsets: IndexSet) {
        let current = AdFilterStore.customLists()
        let removed = offsets.map { current[$0] }
        let keep = current.filter { !removed.contains($0) }
        customListsText = keep.map { $0.url.absoluteString }.joined(separator: "\n")
        for list in removed { lists.forget(list) }
    }

    private func addList() {
        let raw = newListURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.lowercased().hasPrefix("https://"), URL(string: raw)?.host != nil else {
            info = "Enter a full https:// link to a list file."
            return
        }
        if !AdFilterStore.customLists().contains(where: { $0.url.absoluteString == raw }) {
            customListsText = customListsText.isEmpty ? raw : customListsText + "\n" + raw
        }
        newListURL = ""
        if let list = AdFilterStore.customLists().first(where: { $0.url.absoluteString == raw }) {
            lists.update(list)
        }
    }

    // MARK: Domain fields

    private func domainField(_ placeholder: String, text: Binding<String>, action: @escaping () -> Void) -> some View {
        HStack {
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.done)
                .onSubmit(action)
            Button("Add", action: action)
                .buttonStyle(.borderless)
                .disabled(text.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func addBlocked() {
        guard let domain = AdBlocker.normalize(newBlocked) else {
            info = "Enter a plain domain such as ads.example.com."
            return
        }
        if !blocked.contains(domain) { customText = (blocked + [domain]).joined(separator: "\n") }
        newBlocked = ""
    }

    private func addAllowed() {
        guard let domain = AdBlocker.normalize(newAllowed) else {
            info = "Enter a plain domain such as example.com."
            return
        }
        if !allowed.contains(domain) { exemptText = (allowed + [domain]).joined(separator: "\n") }
        newAllowed = ""
    }
}
