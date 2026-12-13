import SwiftUI

/// Settings > Ad Blocking: master switch, pop-ups & banners, own blocked domains, allowed sites, DNS note.
/// Lists are stored as text (one domain per line) so @AppStorage can hold them; `AdBlocker` reads them back.
struct AdBlockSettingsPage: View {
    @AppStorage(AdBlocker.enabledKey) private var enabled: Bool = true
    @AppStorage(AdBlocker.customKey) private var customText: String = ""
    @AppStorage(AdBlocker.exemptKey) private var exemptText: String = ""
    @AppStorage(BrowserSettings.blockPopupsKey) private var blockPopups: Bool = true
    @AppStorage(BrowserSettings.hideBannersKey) private var hideBanners: Bool = true

    @State private var newBlocked = ""
    @State private var newAllowed = ""
    @State private var info: String?

    private var blocked: [String] { AdBlocker.domains(from: customText) }
    private var allowed: [String] { AdBlocker.domains(from: exemptText) }

    var body: some View {
        Form {
            Section {
                Toggle("Block ads & trackers", isOn: $enabled)
            } header: {
                Text("Network blocking")
            } footer: {
                Text("Requests from pages to well-known ad and tracker servers are cancelled before they load. Pages you open, downloads, sign-ins and videos are not blocked. Applies from the next page load.")
            }

            Section {
                Toggle("Block pop-ups & ad redirects", isOn: $blockPopups)
                Toggle("Hide ads & cookie banners", isOn: $hideBanners)
            } header: {
                Text("Pop-ups & banners")
            } footer: {
                Text("Pop-ups: a page may open a new tab only right after you tap, one per tap; sign-in, payment and share pop-ups are always allowed, and ad frames cannot redirect the tab on their own. Banners: well-known cookie / consent bars and ad slots are hidden; nothing is clicked and no cookies are changed. Applies from the next page load.")
            }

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
            .disabled(!enabled)

            Section {
                EmptyView()
            } header: {
                Text("DNS")
            } footer: {
                Text("iOS does not let a web view use its own DNS server, so DNS filtering (Cloudflare Gateway, AdGuard, a DoH profile) stays a system-wide setting. It works underneath this list and the two add up.")
            }
        }
        .settingsPage("Ad Blocking")
        .infoAlert($info)
    }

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
