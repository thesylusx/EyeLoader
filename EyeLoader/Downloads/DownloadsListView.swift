import SwiftUI
import QuickLook

private struct PreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Cosmetic cleanup for row and search text: drops a leftover `?query` / `#fragment`, decodes escapes,
/// and collapses stray whitespace.
private enum DisplayName {
    static func clean(_ raw: String) -> String {
        var name = raw
        if let cut = name.firstIndex(where: { $0 == "?" || $0 == "#" }), cut != name.startIndex {
            name = String(name[..<cut])
        }
        if let decoded = name.removingPercentEncoding { name = decoded }
        name = name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return name.isEmpty ? raw : name
    }
}

/// Status filter chips shown above the download list.
private enum DownloadFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case downloading = "Downloading"
    case completed = "Completed"
    case paused = "Paused"
    case failed = "Failed"

    var id: String { rawValue }

    func matches(_ item: DownloadItem) -> Bool {
        switch self {
        case .all:
            return true
        case .downloading:
            switch item.status {
            case .queued, .probing, .downloading, .merging: return true
            default: return false
            }
        case .completed:
            return item.status == .completed
        case .paused:
            return item.status == .paused
        case .failed:
            return item.status == .failed
        }
    }
}

/** Ordering options for the Downloads list. */
private enum DownloadSort: String, CaseIterable, Identifiable {
    case newest = "Newest first"
    case oldest = "Oldest first"
    case nameAscending = "Name: A–Z"
    case nameDescending = "Name: Z–A"
    case largest = "Largest first"
    case smallest = "Smallest first"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .newest: return "clock"
        case .oldest: return "clock.arrow.circlepath"
        case .nameAscending: return "textaz"
        case .nameDescending: return "textza"
        case .largest: return "arrow.down.to.line"
        case .smallest: return "arrow.up.to.line"
        }
    }
}

/// Downloads tab of the Library sheet: add-link field, filename search, status filter, progress rows, offline file list, multi-select (bulk share / delete).
struct DownloadsListView: View {
    @EnvironmentObject private var downloads: DownloadManager

    @State private var linkText = ""
    @State private var searchText = ""
    @State private var filter = DownloadFilter.all
    @State private var sort = DownloadSort.newest
    @State private var preview: PreviewItem?
    @State private var playing: PreviewItem?
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            addRow
            if downloads.items.isEmpty {
                emptyState
            } else {
                searchRow
                filterRow
                selectHeader
                if visibleItems.isEmpty {
                    noMatchState
                } else {
                    list
                }
            }
        }
        .sheet(item: $preview) { item in
            QuickLookView(url: item.url)
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $playing) { item in
            MediaPlayerView(url: item.url)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selecting { selectionBar }
        }
        .animation(Motion.standard, value: selecting)
        .onChange(of: visibleItems.map { $0.id }) { ids in pruneSelection(keeping: ids) }
        .confirmationDialog(deleteTitle,
                            isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Remove from List (keep files)") { deleteSelected(files: false) }
            if hasCompletedSelected {
                Button("Remove and Delete Files", role: .destructive) { deleteSelected(files: true) }
            }
            Button("Cancel", role: .cancel) { }
        }
    }

    // MARK: Pieces

    private var addRow: some View {
        HStack(spacing: 10) {
            TextField("Paste a direct file link", text: $linkText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { addLink() }
                .font(.system(size: 15))
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))

            Button(action: addLink) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(Theme.accent)
            }
            .buttonStyle(.borderless)
            .disabled(linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Download link")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundColor(Theme.textSecondary)

            TextField("Search downloads", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .font(.system(size: 14))
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DownloadFilter.allCases) { option in
                    Button {
                        filter = option
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(filter == option ? Theme.accent : Theme.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Capsule().fill(Theme.surface))
                            .overlay(Capsule().stroke(filter == option ? Theme.accent : Theme.surfaceStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 1)
        }
        .padding(.bottom, 9)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(Theme.textSecondary)
            Text("No downloads yet.\nOpen a file link in the browser or paste one above.")
                .font(.system(size: 15))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var noMatchState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(Theme.textSecondary)
            Text("No matching downloads")
                .font(.system(size: 15))
                .foregroundColor(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    /// "N items" + Select, or "N selected" + Select All / Done.
    private var selectHeader: some View {
        HStack(spacing: 14) {
            Text(selecting ? "\(selected.count) selected" : (visibleItems.count == 1 ? "1 item" : "\(visibleItems.count) items"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
            Spacer()
            Menu {
                ForEach(DownloadSort.allCases) { option in
                    Button {
                        sort = option
                    } label: {
                        if sort == option {
                            Label(option.rawValue, systemImage: "checkmark")
                        } else {
                            Text(option.rawValue)
                        }
                    }
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 14, weight: .semibold))
            }
            .accessibilityLabel("Sort downloads")
            if selecting {
                Button(allSelected ? "Select None" : "Select All") { toggleAll() }
                    .font(.system(size: 14, weight: .semibold))
                Button("Done") { endSelecting() }
                    .font(.system(size: 14, weight: .semibold))
            } else {
                Button("Select") { selecting = true }
                    .font(.system(size: 14, weight: .semibold))
            }
        }
        .tint(Theme.accent)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    private var list: some View {
        List {
            ForEach(visibleItems) { item in
                DownloadRow(
                    item: item,
                    selecting: selecting,
                    isSelected: selected.contains(item.id),
                    onToggle: { toggle(item.id) },
                    onBeginSelect: {
                        selecting = true
                        selected.insert(item.id)
                    },
                    onOpen: { url in openFile(url) }
                )
                .listRowBackground(Theme.surface)
            }
            .onDelete { offsets in
                // Offsets index the rows on screen, which may be searched and/or filtered.
                let shown = visibleItems
                let ids = offsets.map { shown[$0].id }
                for id in ids { downloads.remove(id, deleteFile: false) }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    /// Bottom action bar (thumb zone): Share files of the selection, Delete the selection.
    private var selectionBar: some View {
        HStack(spacing: 10) {
            ShareLink(items: shareURLs) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(shareURLs.isEmpty ? Theme.textSecondary.opacity(0.5) : Theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(shareURLs.isEmpty)

            Button {
                confirmDelete = true
            } label: {
                Label("Delete", systemImage: "trash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(selected.isEmpty ? Theme.textSecondary.opacity(0.5) : Color.red)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(selected.isEmpty)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: Search and filter logic

    /// Items matching the status filter whose displayed file name contains the query (case-insensitive).
    private var visibleItems: [DownloadItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = downloads.items.filter {
            filter.matches($0)
                && (query.isEmpty || displayedName(for: $0).localizedCaseInsensitiveContains(query))
        }

        return matching.sorted { lhs, rhs in
            switch sort {
            case .newest:
                return lhs.createdAt == rhs.createdAt
                    ? displayedName(for: lhs).localizedStandardCompare(displayedName(for: rhs)) == .orderedAscending
                    : lhs.createdAt > rhs.createdAt
            case .oldest:
                return lhs.createdAt == rhs.createdAt
                    ? displayedName(for: lhs).localizedStandardCompare(displayedName(for: rhs)) == .orderedAscending
                    : lhs.createdAt < rhs.createdAt
            case .nameAscending:
                let comparison = displayedName(for: lhs).localizedStandardCompare(displayedName(for: rhs))
                return comparison == .orderedSame ? lhs.createdAt > rhs.createdAt : comparison == .orderedAscending
            case .nameDescending:
                let comparison = displayedName(for: lhs).localizedStandardCompare(displayedName(for: rhs))
                return comparison == .orderedSame ? lhs.createdAt > rhs.createdAt : comparison == .orderedDescending
            case .largest:
                let leftSize = sortableSize(for: lhs)
                let rightSize = sortableSize(for: rhs)
                return leftSize == rightSize ? lhs.createdAt > rhs.createdAt : leftSize > rightSize
            case .smallest:
                let leftSize = sortableSize(for: lhs)
                let rightSize = sortableSize(for: rhs)
                return leftSize == rightSize ? lhs.createdAt > rhs.createdAt : leftSize < rightSize
            }
        }
    }

    /// Prefer the known final size; fall back to received bytes when the server did not report it.
    private func sortableSize(for item: DownloadItem) -> Int64 {
        if item.status == .completed { return item.savedBytes }
        if item.totalBytes > 0 { return item.totalBytes }
        return downloads.receivedBytes(item)
    }

    private func displayedName(for item: DownloadItem) -> String {
        item.renamedFileName ?? DisplayName.clean(item.fileName)
    }

    // MARK: Selection logic

    private var selectedItems: [DownloadItem] {
        visibleItems.filter { selected.contains($0.id) }
    }

    /// Only finished files can be shared.
    private var shareURLs: [URL] {
        selectedItems.compactMap { downloads.fileURL(for: $0) }
    }

    private var hasCompletedSelected: Bool {
        selectedItems.contains { $0.status == .completed }
    }

    private var allSelected: Bool {
        !visibleItems.isEmpty && visibleItems.allSatisfy { selected.contains($0.id) }
    }

    private var deleteTitle: String {
        let n = selected.count
        return n == 1 ? "Delete 1 selected download?" : "Delete \(n) selected downloads?"
    }

    private func toggle(_ id: UUID) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func toggleAll() {
        if allSelected {
            selected = []
        } else {
            selected = Set(visibleItems.map { $0.id })
        }
    }

    private func endSelecting() {
        selecting = false
        selected = []
    }

    /// Rows hidden by search or filter (or removed) are deselected, so bulk actions never touch unseen items.
    private func pruneSelection(keeping ids: [UUID]) {
        selected.formIntersection(ids)
        if downloads.items.isEmpty {
            searchText = ""
            filter = .all
            endSelecting()
        }
    }

    private func deleteSelected(files: Bool) {
        let ids = Array(selected)
        for id in ids { downloads.remove(id, deleteFile: files) }
        endSelecting()
    }

    // MARK: Actions

    /// Video / audio opens in the custom player, everything else in Quick Look.
    private func openFile(_ url: URL) {
        if MediaKind.isPlayable(url) {
            playing = PreviewItem(url: url)
        } else {
            preview = PreviewItem(url: url)
        }
    }

    private func addLink() {
        var text = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text) else {
            downloads.showToast("That does not look like a valid link")
            return
        }
        downloads.enqueue(url: url)
        linkText = ""
    }
}

// MARK: - Row

private struct DownloadRow: View {
    let item: DownloadItem
    let selecting: Bool
    let isSelected: Bool
    let onToggle: () -> Void
    let onBeginSelect: () -> Void
    let onOpen: (URL) -> Void

    @EnvironmentObject private var downloads: DownloadManager
    /// Same smoothed per-item speed that feeds the live strip, so both always show the same number.
    @ObservedObject private var stats = DownloadStats.shared
    @State private var isRenaming = false
    @State private var renameText = ""

    private var speed: Double { stats.itemSpeeds[item.id] ?? 0 }
    private var displayedName: String { item.renamedFileName ?? DisplayName.clean(item.fileName) }

    private var statusText: String {
        let received = downloads.receivedBytes(item)
        let got = DownloadFormat.bytes(received)
        switch item.status {
        case .queued:
            return "Waiting\u{2026}"
        case .probing:
            return "Checking link\u{2026}"
        case .downloading:
            var text = got
            if item.totalBytes > 0 { text += " of " + DownloadFormat.bytes(item.totalBytes) }
            if speed > 1 {
                text += " \u{2022} " + DownloadFormat.bytes(Int64(speed)) + "/s"
                if item.totalBytes > 0 {
                    let left = max(0, item.totalBytes - received)
                    text += " \u{2022} " + DownloadStats.duration(Double(left) / speed) + " left"
                }
            }
            if item.parts.count > 1 { text += " \u{2022} \(item.parts.count) parts" }
            return text
        case .paused:
            return "Paused \u{2022} " + got
        case .merging:
            return "Finishing\u{2026}"
        case .completed:
            return DownloadFormat.bytes(item.savedBytes)
        case .failed:
            return item.errorMessage ?? "Failed"
        }
    }

    /// Second, quieter line: what will happen on Retry / Resume, or a note about a restarted part.
    private var hintText: String? {
        if item.status == .downloading { return item.note }
        return downloads.resumeNote(item)
    }

    private var statusColor: Color {
        item.status == .failed ? Color.red : Theme.textSecondary
    }

    var body: some View {
        HStack(spacing: 12) {
            if selecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundColor(isSelected ? Theme.accent : Theme.textSecondary)
                    .transition(.opacity)
            }

            Image(systemName: DownloadFormat.icon(for: displayedName))
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(Theme.accent)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.background))

            VStack(alignment: .leading, spacing: 4) {
                Text(displayedName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if item.status == .downloading || item.status == .paused || item.status == .merging {
                    if let fraction = downloads.fraction(item) {
                        ProgressView(value: fraction)
                            .tint(Theme.accent)
                    } else if item.status == .downloading {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(Theme.accent)
                    }
                }

                Text(statusText)
                    .font(.system(size: 12))
                    .foregroundColor(statusColor)
                    .lineLimit(3)

                if let hint = hintText {
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                if selecting {
                    onToggle()
                } else if let url = downloads.fileURL(for: item) {
                    onOpen(url)
                }
            }

            if !selecting { actionButton }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { if selecting { onToggle() } }
        .animation(Motion.standard, value: selecting)
        .contextMenu { menu }
        .alert("Rename Download", isPresented: $isRenaming) {
            TextField("Filename", text: $renameText)
            Button("Cancel", role: .cancel) { }
            Button("Rename") {
                do {
                    try downloads.rename(item.id, to: renameText)
                } catch {
                    downloads.showToast("Rename failed: \(error.localizedDescription)")
                }
            }
        } message: {
            Text("The current file extension will be preserved.")
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if item.status.canPause {
            circleButton("pause.circle.fill") { downloads.pause(item.id) }
        } else if item.status.canResume && !item.isHLS {
            // HLS rows have no Retry: the video list on the page has to start them again.
            circleButton(item.status == .failed ? "arrow.clockwise.circle.fill" : "play.circle.fill") {
                downloads.resume(item.id)
            }
        }
    }

    private func circleButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundColor(Theme.accent)
        }
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private var menu: some View {
        if !selecting {
            Button(action: onBeginSelect) {
                Label("Select", systemImage: "checkmark.circle")
            }
        }
        if let url = downloads.fileURL(for: item) {
            Button {
                onOpen(url)
            } label: {
                Label(MediaKind.isPlayable(url) ? "Play" : "Open",
                      systemImage: MediaKind.isPlayable(url) ? "play.fill" : "eye")
            }
            ShareLink(item: url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
        if item.status == .completed {
            Button {
                renameText = displayedName
                isRenaming = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }
        }
        Button {
            UIPasteboard.general.url = item.url
        } label: {
            Label("Copy Link", systemImage: "link")
        }
        Button(role: .destructive) {
            downloads.remove(item.id, deleteFile: false)
        } label: {
            Label("Remove from List", systemImage: "minus.circle")
        }
        if item.status == .completed {
            Button(role: .destructive) {
                downloads.remove(item.id, deleteFile: true)
            } label: {
                Label("Delete File", systemImage: "trash")
            }
        }
    }
}

// MARK: - Quick Look preview

struct QuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) { }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
