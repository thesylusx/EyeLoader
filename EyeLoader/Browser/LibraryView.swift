import SwiftUI

enum LibraryTab: String, CaseIterable, Identifiable {
    case bookmarks = "Bookmarks"
    case history = "History"
    case downloads = "Downloads"
    var id: String { rawValue }
}

/// Bookmarks + History + Downloads sheet.
struct LibraryView: View {
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var bookmarks: BookmarkStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss

    @State private var selection: LibraryTab
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    init(initialTab: LibraryTab = .bookmarks) {
        _selection = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                NovaSegmented(
                    options: LibraryTab.allCases,
                    selection: $selection,
                    title: { $0.rawValue },
                    badge: { count(for: $0) }
                )
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, 8)
                .padding(.bottom, 10)

                if selection != .downloads {
                    searchField
                }

                switch selection {
                case .bookmarks: bookmarkList
                case .history: historyList
                case .downloads: DownloadsListView()
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if selection == .history && !history.entries.isEmpty {
                        Button("Clear", role: .destructive) { history.clear() }
                    } else if selection == .downloads && downloads.hasFinished {
                        Button("Clear Done") { downloads.clearFinished() }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .tint(Theme.accent)
            .onChange(of: selection) { _ in query = "" }
        }
    }

    // MARK: Header pieces

    private func count(for tab: LibraryTab) -> Int? {
        switch tab {
        case .bookmarks: return bookmarks.items.count
        case .history: return history.entries.count
        case .downloads: return downloads.items.count
        }
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous)
        return HStack(spacing: Theme.Space.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(searchFocused ? Theme.accent : Theme.textSecondary)
            TextField("Search \(selection.rawValue.lowercased())", text: $query)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .font(Theme.Typo.subheadline)
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(height: 44)
        .novaSurface(shape, stroke: searchFocused ? Theme.accent : Theme.surfaceStroke)
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, 4)
    }

    private func matches(_ title: String, _ url: URL) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return true }
        return title.lowercased().contains(needle) || url.absoluteString.lowercased().contains(needle)
    }

    // MARK: Lists

    @ViewBuilder
    private var bookmarkList: some View {
        if bookmarks.items.isEmpty {
            NovaEmptyState(icon: "star",
                           title: "No bookmarks yet",
                           message: "Open a page, then tap the menu and choose Bookmark.")
        } else {
            let items = bookmarks.items.filter { matches($0.title, $0.url) }
            if items.isEmpty {
                noMatches
            } else {
                List {
                    ForEach(items) { item in
                        row(title: item.title, url: item.url, subtitle: item.url.absoluteString)
                            .contextMenu {
                                Button {
                                    open(item.url, newTab: true)
                                } label: {
                                    Label("Open in New Tab", systemImage: "plus.square.on.square")
                                }
                                Button {
                                    shortcuts.add(title: item.title, url: item.url)
                                } label: {
                                    Label("Add to Shortcuts", systemImage: "square.grid.2x2")
                                }
                                Button {
                                    UIPasteboard.general.url = item.url
                                } label: {
                                    Label("Copy Link", systemImage: "link")
                                }
                            }
                    }
                    .onDelete { offsets in
                        let doomed = Set(offsets.map { items[$0].id })
                        let indexes = IndexSet(bookmarks.items.indices.filter { doomed.contains(bookmarks.items[$0].id) })
                        bookmarks.remove(at: indexes)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
    }

    @ViewBuilder
    private var historyList: some View {
        if history.entries.isEmpty {
            NovaEmptyState(icon: "clock",
                           title: "No history yet",
                           message: "Pages you visit will appear here.")
        } else {
            let filtered = history.entries.filter { matches($0.title, $0.url) }
            let grouped = Dictionary(grouping: filtered) { Calendar.current.startOfDay(for: $0.date) }
            let days = grouped.keys.sorted(by: >)
            if days.isEmpty {
                noMatches
            } else {
                List {
                    ForEach(days, id: \.self) { day in
                        let entries = grouped[day] ?? []
                        Section {
                            ForEach(entries) { entry in
                                row(
                                    title: entry.title,
                                    url: entry.url,
                                    subtitle: "\(entry.url.host ?? "") \u{2022} \(entry.date.formatted(date: .omitted, time: .shortened))"
                                )
                                .contextMenu {
                                    Button {
                                        open(entry.url, newTab: true)
                                    } label: {
                                        Label("Open in New Tab", systemImage: "plus.square.on.square")
                                    }
                                    Button {
                                        UIPasteboard.general.url = entry.url
                                    } label: {
                                        Label("Copy Link", systemImage: "link")
                                    }
                                }
                            }
                            .onDelete { offsets in
                                let doomed = Set(offsets.map { entries[$0].id })
                                let indexes = IndexSet(history.entries.indices.filter { doomed.contains(history.entries[$0].id) })
                                history.remove(at: indexes)
                            }
                        } header: {
                            Text(dayTitle(day))
                                .font(Theme.Typo.captionStrong)
                                .foregroundColor(Theme.textSecondary)
                                .textCase(nil)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: Helpers

    private var noMatches: some View {
        NovaEmptyState(icon: "magnifyingglass", title: "No matches", message: "Try a different word or address.")
    }

    private func dayTitle(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .complete, time: .omitted)
    }

    private func row(title: String, url: URL, subtitle: String) -> some View {
        Button {
            open(url, newTab: false)
        } label: {
            HStack(spacing: Theme.Space.m) {
                SiteIcon(url: url, title: title, size: 40)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(title.isEmpty ? (url.host ?? url.absoluteString) : title)
                        .font(Theme.Typo.subheadlineStrong)
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(Theme.Typo.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Theme.Space.xxs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .novaRows()
        .listRowSeparatorTint(Theme.surfaceStroke)
    }

    private func open(_ url: URL, newTab: Bool) {
        if newTab {
            browser.newTab(url: url)
        } else {
            browser.activeTab?.load(url)
        }
        dismiss()
    }
}
