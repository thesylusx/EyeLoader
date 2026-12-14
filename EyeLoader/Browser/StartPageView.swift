import SwiftUI

/// New-tab / home page: calm minimal layout — small wordmark, one soft search bar, quiet quick links, favicon shortcut grid.
/// While typing in the search bar, matching bookmarks and history pages are listed under it (same engine as the
/// address bar, see `AddressSuggestions.swift`).
struct StartPageView: View {
    @ObservedObject var tab: BrowserTab
    var onThemeLongPress: () -> Void
    var onSettings: () -> Void
    var onLibrary: (LibraryTab) -> Void

    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var wallpaper: WallpaperStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var bookmarks: BookmarkStore

    @State private var query = ""
    @State private var showAdd = false
    @State private var newTitle = ""
    @State private var newURL = ""
    @FocusState private var focused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    private var onImage: Bool { wallpaper.image != nil }
    private var primary: Color { onImage ? Color.white : Theme.textPrimary }
    private var secondary: Color { onImage ? Color.white.opacity(0.75) : Theme.textSecondary }

    /// Bookmarks + history matching the typed text (empty when nothing is typed).
    private var suggestions: [AddressSuggestion] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard focused, !text.isEmpty else { return [] }
        return AddressSuggestionEngine.suggestions(
            for: text,
            bookmarks: bookmarks.items,
            history: history.entries
        )
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 28) {
                    topRow
                    Color.clear.frame(height: max(0, geo.size.height * 0.10))
                    VStack(spacing: 10) {
                        searchField
                        if !suggestions.isEmpty {
                            suggestionCard
                        }
                    }
                    quickLinks
                    shortcutGrid
                        .padding(.top, 8)
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(HeroBackground())
        .alert("Add Shortcut", isPresented: $showAdd) {
            TextField("Title (optional)", text: $newTitle)
            TextField("Address", text: $newURL)
            Button("Add") { addShortcut() }
            Button("Cancel", role: .cancel) { }
        }
    }

    // MARK: Sections

    private var topRow: some View {
        HStack(spacing: 10) {
            Text("EyeLoader")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundColor(secondary)
            Spacer()
            ThemeSwitcherButton(onLongPress: onThemeLongPress)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.surface.opacity(0.85)))
                    .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Theme.textSecondary)

            TextField("Search or enter an address", text: $query)
                .focused($focused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { go() }
                .font(.system(size: 17))
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)

            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 52)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(focused ? Theme.accent : Theme.surfaceStroke, lineWidth: focused ? 1.5 : 1))
        .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
    }

    /// Rounded card with the suggestion rows under the search bar.
    private var suggestionCard: some View {
        AddressSuggestionList(
            items: suggestions,
            onOpen: { url in open(url) },
            onFill: { url in query = url.absoluteString }
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
        .transition(.opacity)
    }

    private var quickLinks: some View {
        HStack(spacing: 10) {
            quickChip("Downloads", icon: "arrow.down.circle") { onLibrary(.downloads) }
            quickChip("History", icon: "clock.arrow.circlepath") { onLibrary(.history) }
            quickChip("Bookmarks", icon: "star") { onLibrary(.bookmarks) }
        }
    }

    private func quickChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.accent)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Capsule().fill(Theme.surface.opacity(0.85)))
            .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var shortcutGrid: some View {
        LazyVGrid(columns: columns, spacing: 20) {
            ForEach(shortcuts.items) { item in
                tile(item)
            }
            addTile
        }
    }

    private func tile(_ item: Shortcut) -> some View {
        Button {
            tab.load(item.url)
        } label: {
            VStack(spacing: 8) {
                FaviconTile(shortcut: item)
                    .frame(width: 58, height: 58)
                Text(item.title)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                browser.newTab(url: item.url)
            } label: {
                Label("Open in New Tab", systemImage: "plus.square.on.square")
            }
            Button(role: .destructive) {
                shortcuts.remove(item)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    private var addTile: some View {
        Button {
            showAdd = true
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(secondary)
                    .frame(width: 58, height: 58)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface.opacity(0.5)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
                Text("Add")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func go() {
        focused = false
        guard let url = URLResolver.resolve(query) else { return }
        query = ""
        tab.load(url)
    }

    /// Tap on a suggestion: close the keyboard and open the page.
    private func open(_ url: URL) {
        focused = false
        query = ""
        tab.load(url)
    }

    private func addShortcut() {
        defer {
            newTitle = ""
            newURL = ""
        }
        let raw = newURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URLResolver.resolve(raw) else { return }
        let typed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = (url.host ?? raw).replacingOccurrences(of: "www.", with: "")
        shortcuts.add(title: typed.isEmpty ? fallback : typed, url: url)
    }
}

/// Site icon from the favicon service, with a colored letter tile as fallback.
private struct FaviconTile: View {
    let shortcut: Shortcut

    private static let palette: [Color] = [
        Color(red: 0.20, green: 0.52, blue: 0.96),
        Color(red: 0.90, green: 0.30, blue: 0.35),
        Color(red: 0.20, green: 0.70, blue: 0.50),
        Color(red: 0.95, green: 0.60, blue: 0.15),
        Color(red: 0.58, green: 0.38, blue: 0.90),
        Color(red: 0.15, green: 0.65, blue: 0.80)
    ]

    private var faviconURL: URL? {
        guard let host = shortcut.url.host else { return nil }
        return URL(string: "https://www.google.com/s2/favicons?sz=128&domain=\(host)")
    }

    private var letter: String {
        String(shortcut.title.prefix(1)).uppercased()
    }

    private var tint: Color {
        let sum = shortcut.title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Self.palette[sum % Self.palette.count]
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)

            AsyncImage(url: faviconURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .padding(14)
                default:
                    Text(letter)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(tint)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
    }
}
