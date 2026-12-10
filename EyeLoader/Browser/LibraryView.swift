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

    init(initialTab: LibraryTab = .bookmarks) {
        _selection = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $selection) {
                    ForEach(LibraryTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(16)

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
        }
    }

    // MARK: Lists

    @ViewBuilder
    private var bookmarkList: some View {
        if bookmarks.items.isEmpty {
            emptyState("No bookmarks yet.\nOpen a page, then tap the menu (\u{2022}\u{2022}\u{2022}) > Bookmark.", icon: "star")
        } else {
            List {
                ForEach(bookmarks.items) { item in
                    row(title: item.title, url: item.url, subtitle: item.url.absoluteString)
                        .listRowBackground(Theme.surface)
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
                        }
                }
                .onDelete { bookmarks.remove(at: $0) }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private var historyList: some View {
        if history.entries.isEmpty {
            emptyState("No history yet.", icon: "clock")
        } else {
            List {
                ForEach(history.entries) { entry in
                    row(
                        title: entry.title,
                        url: entry.url,
                        subtitle: "\(entry.url.host ?? "") \u{2022} \(entry.date.formatted(date: .abbreviated, time: .shortened))"
                    )
                    .listRowBackground(Theme.surface)
                    .contextMenu {
                        Button {
                            open(entry.url, newTab: true)
                        } label: {
                            Label("Open in New Tab", systemImage: "plus.square.on.square")
                        }
                    }
                }
                .onDelete { history.remove(at: $0) }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    // MARK: Helpers

    private func row(title: String, url: URL, subtitle: String) -> some View {
        Button {
            open(url, newTab: false)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title.isEmpty ? (url.host ?? url.absoluteString) : title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func emptyState(_ text: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundColor(Theme.textSecondary)
            Text(text)
                .font(.system(size: 15))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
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
