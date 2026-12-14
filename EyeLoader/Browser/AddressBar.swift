import SwiftUI
import UIKit

/// Address / search field + theme switcher. Sits at the BOTTOM of the screen (above the bottom bar) so it is
/// reachable with the thumb. Settings now live in the browser menu.
/// When the page has downloadable video / audio, a download button appears next to the field.
/// While typing, matching bookmarks and history pages are listed above the field (`AddressSuggestions.swift`).
/// Not typing: swipe the field right-to-left = previous tab, left-to-right = new tab; long-press the address text =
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
            }

            HStack(spacing: 10) {
                field

                if focused {
                    Button("Cancel") { focused = false }
                        .font(.system(size: 16))
                        .foregroundColor(Theme.accent)
                } else {
                    if tab.mediaCount > 0 {
                        mediaButton
                    }
                    ThemeSwitcherButton(onLongPress: onThemeLongPress)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, isEditing ? 8 : 2)
        }
        .animation(Motion.standard, value: tab.mediaCount > 0)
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
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.accent))
                .overlay(alignment: .topTrailing) {
                    Text("\(tab.mediaCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(Capsule().fill(Color.red))
                        .offset(x: 4, y: -4)
                }
        }
        .buttonStyle(.plain)
        .transition(.scale.combined(with: .opacity))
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

    /// Right-to-left swipe = previous tab, left-to-right = new tab (only while not typing, mostly horizontal).
    private func handleSwipe(_ move: CGSize) {
        guard !focused, abs(move.width) > 60, abs(move.width) > abs(move.height) * 2 else { return }
        if move.width < 0 {
            if browser.selectPreviousTab() {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        } else {
            browser.newTab()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
