import SwiftUI
import QuickLook

private struct PreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Display-only cleanup of a download's file name for the rows (the real file name is never changed):
/// drops a leftover `?query` / `#fragment`, decodes %20-style escapes, and collapses stray whitespace.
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

/// Tint of a file-type tile (presentation only).
private enum FileTint {
    static func color(for fileName: String) -> Color {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "mp4", "mkv", "mov", "webm", "avi", "m4v", "ts", "mpg", "mpeg", "3gp":
            return Theme.accent
        case "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus", "wma":
            return Color(red: 0.93, green: 0.30, blue: 0.55)
        case "zip", "rar", "7z", "tar", "gz":
            return Color.orange
        case "jpg", "jpeg", "png", "gif", "webp", "heic":
            return Color.green
        case "pdf", "doc", "docx", "txt", "epub", "xls", "xlsx", "ppt", "pptx":
            return Color.blue
        case "ipa", "apk", "deb", "dmg":
            return Color.teal
        default:
            return Color.gray
        }
    }
}

/// Downloads tab of the Library sheet: add-link field, grouped progress rows (In progress / Failed / Completed),
/// swipe actions, multi-select (bulk share / delete). Presentation only: every action goes through the unchanged
/// `DownloadManager` API.
struct DownloadsListView: View {
    @EnvironmentObject private var downloads: DownloadManager

    @State private var linkText = ""
    @State private var preview: PreviewItem?
    @State private var playing: PreviewItem?
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var confirmDelete = false

    private var activeItems: [DownloadItem] {
        downloads.items.filter {
            $0.status == .queued || $0.status == .probing || $0.status == .downloading
                || $0.status == .paused || $0.status == .merging
        }
    }

    private var failedItems: [DownloadItem] {
        downloads.items.filter { $0.status == .failed }
    }

    private var completedItems: [DownloadItem] {
        downloads.items.filter { $0.status == .completed }
    }

    var body: some View {
        VStack(spacing: 0) {
            addRow
            if downloads.items.isEmpty {
                NovaEmptyState(icon: "arrow.down.circle",
                               title: "No downloads yet",
                               message: "Open a file link in the browser or paste one above.")
            } else {
                selectHeader
                list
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
        .onChange(of: downloads.items.count) { _ in pruneSelection() }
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
        HStack(spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "link")
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(Theme.textSecondary)
                TextField("Paste a direct file link", text: $linkText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.go)
                    .onSubmit { addLink() }
                    .font(Theme.Typo.body)
                    .foregroundColor(Theme.textPrimary)
                    .tint(Theme.accent)
                if linkText.isEmpty {
                    Button {
                        if let pasted = UIPasteboard.general.string { linkText = pasted }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(Theme.Typo.subheadlineStrong)
                            .foregroundColor(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Paste")
                }
            }
            .padding(.horizontal, Theme.Space.m)
            .frame(height: 44)
            .novaSurface(Capsule())

            Button(action: addLink) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.accentGradient)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
            .accessibilityLabel("Download link")
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.bottom, Theme.Space.m)
    }

    /// "2 active \u{2022} 5 completed" + Select, or "N selected" + Select All / Done.
    private var selectHeader: some View {
        HStack(spacing: Theme.Space.m) {
            Text(selecting ? "\(selected.count) selected" : summaryText)
                .font(Theme.Typo.captionStrong)
                .foregroundColor(Theme.textSecondary)
            Spacer()
            if selecting {
                Button(allSelected ? "Select None" : "Select All") { toggleAll() }
                    .font(Theme.Typo.subheadlineStrong)
                Button("Done") { endSelecting() }
                    .font(Theme.Typo.subheadlineStrong)
            } else {
                Button("Select") { selecting = true }
                    .font(Theme.Typo.subheadlineStrong)
            }
        }
        .tint(Theme.accent)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    private var summaryText: String {
        var parts: [String] = []
        if !activeItems.isEmpty { parts.append("\(activeItems.count) in progress") }
        if !failedItems.isEmpty { parts.append("\(failedItems.count) failed") }
        if !completedItems.isEmpty { parts.append("\(completedItems.count) completed") }
        return parts.joined(separator: " \u{2022} ")
    }

    private var list: some View {
        List {
            section("In progress", items: activeItems)
            section("Failed", items: failedItems)
            section("Completed", items: completedItems)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func section(_ title: String, items: [DownloadItem]) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items) { item in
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
                    .novaRows()
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            downloads.remove(item.id, deleteFile: false)
                        } label: {
                            Label("Remove", systemImage: "minus.circle")
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        if item.status.canPause {
                            Button {
                                downloads.pause(item.id)
                            } label: {
                                Label("Pause", systemImage: "pause.fill")
                            }
                            .tint(Theme.warning)
                        } else if item.status.canResume && !item.isHLS {
                            Button {
                                downloads.resume(item.id)
                            } label: {
                                Label(item.status == .failed ? "Retry" : "Resume",
                                      systemImage: item.status == .failed ? "arrow.clockwise" : "play.fill")
                            }
                            .tint(Theme.accent)
                        }
                    }
                }
            } header: {
                Text(title)
                    .font(Theme.Typo.captionStrong)
                    .foregroundColor(Theme.textSecondary)
                    .textCase(nil)
            }
        }
    }

    /// Bottom action bar (thumb zone): Share files of the selection, Delete the selection.
    private var selectionBar: some View {
        HStack(spacing: 10) {
            ShareLink(items: shareURLs) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(Theme.Typo.subheadlineStrong)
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
                    .foregroundColor(selected.isEmpty ? Theme.textSecondary.opacity(0.5) : Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(selected.isEmpty)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, Theme.Space.xs)
        .novaGlass(RoundedRectangle(cornerRadius: Theme.Radius.xl, style: .continuous))
        .novaShadow(.floating)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: Selection logic

    private var selectedItems: [DownloadItem] {
        downloads.items.filter { selected.contains($0.id) }
    }

    /// Only finished files can be shared.
    private var shareURLs: [URL] {
        selectedItems.compactMap { downloads.fileURL(for: $0) }
    }

    private var hasCompletedSelected: Bool {
        selectedItems.contains { $0.status == .completed }
    }

    private var allSelected: Bool {
        !downloads.items.isEmpty && selected.count == downloads.items.count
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
            selected = Set(downloads.items.map { $0.id })
        }
    }

    private func endSelecting() {
        selecting = false
        selected = []
    }

    private func pruneSelection() {
        let ids = Set(downloads.items.map { $0.id })
        selected = selected.intersection(ids)
        if ids.isEmpty { endSelecting() }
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

// MARK: - Progress bar

/// Slim capsule progress with the accent gradient (grey while paused).
private struct NovaProgressBar: View {
    let fraction: Double
    let paused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.fill)
                fill.frame(width: max(6, geo.size.width * CGFloat(min(max(fraction, 0), 1))))
            }
        }
        .frame(height: 6)
        .animation(Motion.standard, value: fraction)
    }

    @ViewBuilder
    private var fill: some View {
        if paused {
            Capsule().fill(Theme.textSecondary.opacity(0.55))
        } else {
            Capsule().fill(Theme.accentGradient)
        }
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

    private var speed: Double { stats.itemSpeeds[item.id] ?? 0 }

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
        item.status == .failed ? Theme.danger : Theme.textSecondary
    }

    private var showsProgress: Bool {
        item.status == .downloading || item.status == .paused || item.status == .merging
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if selecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(Theme.Typo.title)
                    .foregroundColor(isSelected ? Theme.accent : Theme.textSecondary)
                    .transition(.opacity)
            }

            fileTile

            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(DisplayName.clean(item.fileName))
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if showsProgress {
                    if let fraction = downloads.fraction(item) {
                        NovaProgressBar(fraction: fraction, paused: item.status == .paused)
                    } else if item.status == .downloading {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(Theme.accent)
                    }
                }

                Text(statusText)
                    .font(Theme.Typo.caption)
                    .foregroundColor(statusColor)
                    .lineLimit(3)

                if let hint = hintText {
                    Text(hint)
                        .font(Theme.Typo.micro)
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
    }

    /// File-type icon on a tinted tile.
    private var fileTile: some View {
        let tint = FileTint.color(for: item.fileName)
        return Image(systemName: DownloadFormat.icon(for: item.fileName))
            .font(.system(size: 19, weight: .semibold))
            .foregroundColor(tint)
            .frame(width: 42, height: 42)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).fill(tint.opacity(0.14)))
    }

    @ViewBuilder
    private var actionButton: some View {
        if item.status.canPause {
            circleButton("pause.circle.fill", label: "Pause") { downloads.pause(item.id) }
        } else if item.status.canResume && !item.isHLS {
            // HLS rows have no Retry: the video list on the page has to start them again.
            circleButton(item.status == .failed ? "arrow.clockwise.circle.fill" : "play.circle.fill",
                         label: item.status == .failed ? "Retry" : "Resume") {
                downloads.resume(item.id)
            }
        }
    }

    private func circleButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundColor(Theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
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
