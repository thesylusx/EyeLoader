import SwiftUI
import UIKit

/// Top bar: address/search field + theme switcher + settings.
struct AddressBar: View {
    @ObservedObject var tab: BrowserTab
    var onThemeLongPress: () -> Void
    var onSettings: () -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            field

            if focused {
                Button("Cancel") { focused = false }
                    .font(.system(size: 16))
                    .foregroundColor(Theme.accent)
            } else {
                ThemeSwitcherButton(onLongPress: onThemeLongPress)

                Button(action: onSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.surface))
                        .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .onAppear { syncText() }
        .onChange(of: tab.url) { _ in if !focused { syncText() } }
        .onChange(of: tab.isHome) { _ in if !focused { syncText() } }
        .onChange(of: focused) { isFocused in
            if isFocused {
                text = tab.isHome ? "" : (tab.url?.absoluteString ?? "")
            } else {
                syncText()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            if let field = note.object as? UITextField {
                DispatchQueue.main.async { field.selectAll(nil) }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: leadingIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.textSecondary)

            TextField("Search or enter address", text: $text)
                .focused($focused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { submit() }
                .font(.system(size: 16))
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)

            if focused {
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            } else if !tab.isHome && tab.url != nil {
                Button { tab.reloadOrStop() } label: {
                    Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
    }

    private var leadingIcon: String {
        if !tab.isHome, tab.url?.scheme == "https" { return "lock.fill" }
        return "magnifyingglass"
    }

    private func syncText() {
        guard !tab.isHome, let url = tab.url else {
            text = ""
            return
        }
        if let host = url.host, url.scheme?.hasPrefix("http") == true {
            text = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        } else {
            text = url.absoluteString
        }
    }

    private func submit() {
        focused = false
        guard let url = URLResolver.resolve(text) else { return }
        tab.load(url)
    }
}
