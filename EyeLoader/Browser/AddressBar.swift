import SwiftUI
import UIKit

/// Address / search field + theme switcher. Sits at the BOTTOM of the screen (above the bottom bar) so it is
/// reachable with the thumb. Settings now live in the browser menu.
/// When the page has downloadable video / audio, a download button appears next to the field.
/// While typing, matching bookmarks and history pages are listed above the field (`AddressSuggestions.swift`).
/// Not typing: swipe the field right-to-left = new tab, left-to-right = previous tab; long-press the address text =
/// Copy Link / Share / Paste & Go.
struct AddressBar: View {
    @ObservedObject var tab: BrowserTab
    /// true while the field is focused; the screen hides the bottom bar then.
    @Binding var isEditing: Bool
    var onThemeLongPress: () -> Void

    @EnvironmentObject private var themeManager: ThemeManager
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var bookmarks: BookmarkStore
    @EnvironmentObject private var browser: BrowserManager
    @State private var text = ""
    /// The address that was put into the field when it got focus; no suggestions until the text differs from it.
    @State private var prefill = ""
    @State private var showMedia = false
    @FocusState private var focused: Bool

    /// Bookmarks + history that match what the user has typed (empty when not typing).
    private var suggestions: [AddressSuggestion] {
        guard focused, text != prefill else { return [] }
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return AddressSuggestionEngine.suggestions(
            for: query,
            bookmarks: bookmarks.items,
            history: history.entries
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            if !suggestions.isEmpty {
                AddressSuggestionList(
                    items: suggestions,
                    onOpen: { url in open(url) },
                    onFill: { url in text = url.absoluteString }
                )
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                            .stroke(Theme.surfaceStroke, lineWidth: 1))
                .novaShadow(.card)
                .padding(.horizontal, Theme.Space.m)
                .padding(.bottom, Theme.Space.s)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: Theme.Space.m) {
                field

                if focused {
                    Button("Cancel") { focused = false }
                        .font(Theme.Typo.subheadlineStrong)
                        .foregroundColor(Theme.accent)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    if tab.mediaCount > 0 {
                        mediaButton
                    }
                    ThemeSwitcherButton(onLongPress: onThemeLongPress)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.top, 6)
            .padding(.bottom, isEditing ? 8 : 2)
            .animation(Motion.standard, value: focused)
        }
        .animation(Motion.standard, value: tab.mediaCount > 0)
        .animation(Motion.standard, value: suggestions.isEmpty)
        .onAppear { syncText() }
        .onDisappear { isEditing = false }
        .onChange(of: tab.url) { _ in if !focused { syncText() } }
        .onChange(of: tab.isHome) { _ in if !focused { syncText() } }
        .onChange(of: focused) { isFocused in
            isEditing = isFocused
            if isFocused {
                text = tab.isHome ? "" : (tab.url?.absoluteString ?? "")
                prefill = text
            } else {
                prefill = ""
                syncText()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            if let field = note.object as? UITextField {
                DispatchQueue.main.async { field.selectAll(nil) }
            }
        }
        .sheet(isPresented: $showMedia) {
            MediaSheet(detector: tab.detector)
                .preferredColorScheme(themeManager.mode.colorScheme)
                .presentationDetents([.medium, .large])
        }
    }

    /// Opens the list of videos / audio found on this page.
    private var mediaButton: some View {
        Button { showMedia = true } label: {
            Image(systemName: "film")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 42, height: 42)
                .background(Circle().fill(Theme.accentGradient))
                .shadow(color: Theme.accent.opacity(0.35), radius: 8, x: 0, y: 3)
                .overlay(alignment: .topTrailing) {
                    Text("\(tab.mediaCount)")
                        .font(Theme.Typo.micro)
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(Theme.danger))
                        .offset(x: 4, y: -4)
                }
        }
        .buttonStyle(.novaPress)
        .accessibilityLabel("Videos on this page")
        .transition(.scale.combined(with: .opacity))
    }

    private var field: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: leadingIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(leadingTint)

            TextField("Search or enter address", text: $text)
                .focused($focused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { submit() }
                .font(Theme.Typo.body)
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)
                // Not typing: a plain layer on top takes tap (start typing) and long-press (menu) itself.
                .allowsHitTesting(focused)
                .overlay {
                    if !focused {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { focused = true }
                            .contextMenu { addressMenu }
                    }
                }

            if focused {
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            } else if !tab.isHome && tab.url != nil {
                Button { tab.reloadOrStop() } label: {
                    Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.isLoading ? "Stop loading" : "Reload")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(focused ? Theme.accent : Theme.surfaceStroke, lineWidth: focused ? 1.5 : 1))
        .novaShadow(.low)
        .animation(Motion.spring, value: focused)
        .simultaneousGesture(
            DragGesture(minimumDistance: 28)
                .onEnded { value in handleSwipe(value.translation) }
        )
    }

    /// Long-press menu of the address text.
    @ViewBuilder
    private var addressMenu: some View {
        if !tab.isHome, let url = tab.url {
            Button {
                UIPasteboard.general.string = url.absoluteString
                DownloadManager.shared.showToast("Link copied")
            } label: {
                Label("Copy Link", systemImage: "doc.on.doc")
            }
            ShareLink(item: url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
        if UIPasteboard.general.hasStrings {
            Button { pasteAndGo() } label: {
                Label("Paste & Go", systemImage: "doc.on.clipboard")
            }
        }
    }

    /// https = lock, plain http = warning triangle, everything else = magnifier.
    private var leadingIcon: String {
        if tab.isHome { return "magnifyingglass" }
        let scheme = tab.url?.scheme
        if scheme == "https" { return "lock.fill" }
        if scheme == "http" { return "exclamationmark.triangle.fill" }
        return "magnifyingglass"
    }

    private var leadingTint: Color {
        if focused { return Theme.accent }
        if tab.isHome { return Theme.textSecondary }
        let scheme = tab.url?.scheme
        if scheme == "https" { return Theme.success }
        if scheme == "http" { return Theme.warning }
        return Theme.textSecondary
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

    /// Tap on a suggestion: close the keyboard and open the page.
    private func open(_ url: URL) {
        focused = false
        tab.load(url)
    }

    private func pasteAndGo() {
        guard let pasted = UIPasteboard.general.string,
              let url = URLResolver.resolve(pasted) else { return }
        tab.load(url)
    }

    /// Right-to-left swipe = new tab, left-to-right = previous tab (only while not typing, mostly horizontal).
    private func handleSwipe(_ move: CGSize) {
        guard !focused, abs(move.width) > 60, abs(move.width) > abs(move.height) * 2 else { return }
        if move.width < 0 {
            browser.newTab()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else {
            if browser.selectPreviousTab() {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }
}
