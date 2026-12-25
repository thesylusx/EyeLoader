import SwiftUI

/// New-tab / home page: greeting hero, one large search bar, three live library cards and a shortcut grid.
/// While typing in the search bar, matching bookmarks and history pages are listed under it (same engine as the
/// address bar, see `AddressSuggestions.swift`).
/// On a custom wallpaper every panel switches to a dark material, so text keeps its contrast on any photo.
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
    @EnvironmentObject private var downloads: DownloadManager

    @State private var query = ""
    @State private var showAdd = false
    @State private var newTitle = ""
    @State private var newURL = ""
    @State private var appeared = false
    @FocusState private var focused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    private var onImage: Bool { wallpaper.image != nil }
    /// Text drawn straight on the hero (not inside a panel).
    private var heroPrimary: Color { onImage ? Color.white : Theme.textPrimary }
    private var heroSecondary: Color { onImage ? Color.white.opacity(0.75) : Theme.textSecondary }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Good night"
        }
    }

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
                VStack(spacing: Theme.Space.xl) {
                    topRow
                        .modifier(StartReveal(shown: appeared, order: 0))
                    hero
                        .padding(.top, max(0, geo.size.height * 0.03))
                        .modifier(StartReveal(shown: appeared, order: 1))
                    VStack(spacing: Theme.Space.m) {
                        searchField
                        if !suggestions.isEmpty {
                            suggestionCard
                        }
                    }
                    .modifier(StartReveal(shown: appeared, order: 2))
                    quickLinks
                        .modifier(StartReveal(shown: appeared, order: 3))
                    shortcutSection
                        .modifier(StartReveal(shown: appeared, order: 4))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(HeroBackground())
        .animation(Motion.standard, value: suggestions.isEmpty)
        .onAppear { appeared = true }
        .alert("Add Shortcut", isPresented: $showAdd) {
            TextField("Title (optional)", text: $newTitle)
            TextField("Address", text: $newURL)
            Button("Add") { addShortcut() }
            Button("Cancel", role: .cancel) { }
        }
    }

    // MARK: Sections

    private var topRow: some View {
        HStack(spacing: Theme.Space.m) {
            NovaWordmark(size: 28, color: heroPrimary)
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
            .buttonStyle(.novaPress)
            .accessibilityLabel("Settings")
        }
    }

    private var hero: some View {
        VStack(spacing: Theme.Space.s) {
            Text(greeting)
                .font(Theme.Typo.largeTitle)
                .foregroundColor(heroPrimary)
            Text("Where to next?")
                .font(Theme.Typo.subheadline)
                .foregroundColor(heroSecondary)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(focused ? Theme.accent : Theme.textSecondary)

            TextField("Search or enter an address", text: $query)
                .focused($focused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { go() }
                .font(Theme.Typo.body)
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)

            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")

                Button(action: go) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Theme.accentGradient)
                }
                .buttonStyle(.novaPress)
                .accessibilityLabel("Go")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, query.isEmpty ? 18 : 10)
        .frame(height: 56)
        .modifier(StartPanel(onImage: onImage, radius: 28))
        .overlay(
            Capsule()
                .stroke(Theme.accent, lineWidth: focused ? 1.6 : 0)
        )
        .shadow(color: focused ? Theme.accent.opacity(0.28) : Color.black.opacity(0.06),
                radius: focused ? 16 : 10, x: 0, y: 4)
        .animation(Motion.spring, value: focused)
        .animation(Motion.standard, value: query.isEmpty)
    }

    /// Rounded card with the suggestion rows under the search bar.
    private var suggestionCard: some View {
        AddressSuggestionList(
            items: suggestions,
            onOpen: { url in open(url) },
            onFill: { url in query = url.absoluteString }
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
        .novaShadow(.card)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    // Library cards -----------------------------------------------------------------------------------

    private var quickLinks: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("YOUR LIBRARY")
                    .font(Theme.Typo.micro)
                    .tracking(0.8)
                    .foregroundColor(heroSecondary)
                Spacer()
                Text("Saved for later")
                    .font(Theme.Typo.caption)
                    .foregroundColor(heroSecondary.opacity(0.8))
            }
            HStack(spacing: Theme.Space.m) {
                quickCard("Downloads", downloadsSubtitle, icon: "arrow.down.circle.fill", tint: Theme.success) {
                    onLibrary(.downloads)
                }
                quickCard("History", history.entries.isEmpty ? "Empty" : "\(history.entries.count) pages",
                          icon: "clock.fill", tint: Theme.brandBlue) {
                    onLibrary(.history)
                }
                quickCard("Bookmarks", bookmarks.items.isEmpty ? "None yet" : "\(bookmarks.items.count) saved",
                          icon: "star.fill", tint: Theme.brandGold) {
                    onLibrary(.bookmarks)
                }
            }
        }
    }

    private var downloadsSubtitle: String {
        if downloads.activeCount > 0 { return "\(downloads.activeCount) active" }
        return downloads.items.isEmpty ? "None yet" : "\(downloads.items.count) files"
    }

    private func quickCard(_ title: String,
                           _ subtitle: String,
                           icon: String,
                           tint: Color,
                           action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                NovaIconTile(symbol: icon, tint: tint, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.Typo.subheadlineStrong)
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subtitle)
                        .font(Theme.Typo.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.m)
            .modifier(StartPanel(onImage: onImage, radius: Theme.Radius.l))
        }
        .buttonStyle(.novaPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(subtitle)")
    }

    // Shortcuts ---------------------------------------------------------------------------------------

    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("SHORTCUTS")
                .font(Theme.Typo.micro)
                .tracking(0.8)
                .foregroundColor(heroSecondary)
                .padding(.leading, 6)

            LazyVGrid(columns: columns, spacing: Theme.Space.l) {
                ForEach(shortcuts.items) { item in
                    tile(item)
                }
                addTile
            }
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, Theme.Space.l)
            .modifier(StartPanel(onImage: onImage, radius: Theme.Radius.xl))
        }
    }

    private func tile(_ item: Shortcut) -> some View {
        Button {
            Haptics.tap()
            tab.load(item.url)
        } label: {
            VStack(spacing: Theme.Space.s) {
                SiteIcon(url: item.url, title: item.title, size: 58)
                Text(item.title)
                    .font(Theme.Typo.caption)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.novaPress)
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
            VStack(spacing: Theme.Space.s) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 58, height: 58)
                    .overlay(
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(Theme.textSecondary.opacity(0.5),
                                          style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                    )
                Text("Add")
                    .font(Theme.Typo.caption)
                    .foregroundColor(Theme.textPrimary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.novaPress)
        .accessibilityLabel("Add shortcut")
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

// MARK: - Panels and entrance animation

/// Card / field background of the start page. With a wallpaper it is a dark material (the content inside
/// is switched to the dark palette, so contrast holds on bright photos); otherwise a plain surface.
private struct StartPanel: ViewModifier {
    let onImage: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if onImage {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                .environment(\.colorScheme, .dark)
        } else {
            content
                .background(shape.fill(Theme.surface))
                .overlay(shape.strokeBorder(Theme.surfaceStroke, lineWidth: 1))
        }
    }
}

/// Staggered fade + rise when the page appears.
private struct StartReveal: ViewModifier {
    let shown: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 16)
            .animation(Motion.slow.delay(Double(order) * 0.05), value: shown)
    }
}
