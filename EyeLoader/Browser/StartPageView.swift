import SwiftUI

/// New-tab / home page: wallpaper hero, big search bar, quick links, favicon shortcut grid.
struct StartPageView: View {
    @ObservedObject var tab: BrowserTab
    var onThemeLongPress: () -> Void
    var onSettings: () -> Void
    var onLibrary: (LibraryTab) -> Void

    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var wallpaper: WallpaperStore

    @State private var query = ""
    @State private var showAdd = false
    @State private var newTitle = ""
    @State private var newURL = ""
    @FocusState private var focused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    private var onImage: Bool { wallpaper.image != nil }
    private var primary: Color { onImage ? Color.white : Theme.textPrimary }
    private var secondary: Color { onImage ? Color.white.opacity(0.75) : Theme.textSecondary }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 26) {
                topRow
                logoBlock
                searchField
                quickLinks
                shortcutGrid
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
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
        HStack(spacing: 12) {
            Spacer()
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

    private var logoBlock: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.accentGradient)
                Image(systemName: "eye.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(width: 70, height: 70)
            .shadow(color: Theme.accent.opacity(0.45), radius: 16, x: 0, y: 6)

            Text("EyeLoader")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(primary)
        }
        .padding(.top, 14)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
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
        .frame(height: 54)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.accentGradient, lineWidth: 1.5))
        .shadow(color: Color.black.opacity(0.12), radius: 14, x: 0, y: 6)
    }

    private var quickLinks: some View {
        HStack(spacing: 12) {
            quickButton("Downloads", icon: "arrow.down.circle") { onLibrary(.downloads) }
            quickButton("History", icon: "clock.arrow.circlepath") { onLibrary(.history) }
            quickButton("Bookmarks", icon: "star") { onLibrary(.bookmarks) }
        }
    }

    private func quickButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(Theme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var shortcutGrid: some View {
        LazyVGrid(columns: columns, spacing: 18) {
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
                    .frame(width: 64, height: 64)
                Text(item.title)
                    .font(.system(size: 12, weight: .medium))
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
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(secondary)
                    .frame(width: 64, height: 64)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface.opacity(0.55)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
                Text("Add")
                    .font(.system(size: 12, weight: .medium))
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
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(tint)
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
    }
}
