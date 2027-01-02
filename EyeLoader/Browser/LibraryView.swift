import SwiftUI

enum LibraryTab: String, CaseIterable, Identifiable {
    case bookmarks = "Bookmarks"
    case history = "History"
    case downloads = "Downloads"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .bookmarks: return "bookmark.fill"
        case .history: return "clock.fill"
        case .downloads: return "arrow.down.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .bookmarks: return Color(uiColor: UIColor(hex: 0xF2B84B))
        case .history: return Color(uiColor: UIColor(hex: 0x35B8D8))
        case .downloads: return Theme.accent
        }
    }
}

/// Bookmarks + History + Downloads sheet.
struct LibraryView: View {
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var bookmarks: BookmarkStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var shortcuts: ShortcutStore
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss

    @Binding private var selection: LibraryTab

    init(selection: Binding<LibraryTab>) {
        self._selection = selection
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if downloads.activeCount > 0 {
                    Button {
                        selection = .downloads
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundColor(Theme.accent)
                                Text(downloads.activeCount == 1
                                     ? "1 download in progress"
                                     : "\(downloads.activeCount) downloads in progress")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.textPrimary)
                                Spacer()
                                Text("View")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.accent)
                            }
                            if let progress = downloads.overallFraction {
                                ProgressView(value: progress)
                                    .tint(Theme.accent)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.surfaceStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                HStack(spacing: 8) {
                    ForEach(LibraryTab.allCases) { tab in
                        Button {
                            withAnimation(Motion.standard) { selection = tab }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 12, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundColor(tab.tint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(tab.tint.opacity(selection == tab ? 0.22 : 0.07))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(tab.tint.opacity(selection == tab ? 0.55 : 0.16), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == tab ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                switch selection {
                case .bookmarks: bookmarkList
                case .history: historyList
                case .downloads: DownloadsListView()
                }
            }
            .overlay(alignment: .top) {
                if let message = downloads.toast {
                    Button {
                        withAnimation(Motion.standard) { selection = .downloads }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "bell.badge.fill")
                            Text(message)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                        .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(Motion.standard, value: downloads.toast)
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
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface))
                    }
                    .accessibilityLabel("Close Library")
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
