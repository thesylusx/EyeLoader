import SwiftUI
import QuickLook

private struct PreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// Downloads tab of the Library sheet: add-link field, progress rows, offline file list.
struct DownloadsListView: View {
    @EnvironmentObject private var downloads: DownloadManager

    @State private var linkText = ""
    @State private var preview: PreviewItem?

    var body: some View {
        VStack(spacing: 0) {
            addRow
            if downloads.items.isEmpty {
                emptyState
            } else {
                list
            }
        }
        .sheet(item: $preview) { item in
            QuickLookView(url: item.url)
                .ignoresSafeArea()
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

    private var list: some View {
        List {
            ForEach(downloads.items) { item in
                DownloadRow(item: item) { url in
                    preview = PreviewItem(url: url)
                }
                .listRowBackground(Theme.surface)
            }
            .onDelete { offsets in
                let ids = offsets.map { downloads.items[$0].id }
                for id in ids { downloads.remove(id, deleteFile: false) }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: Actions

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
    let onOpen: (URL) -> Void

    @EnvironmentObject private var downloads: DownloadManager

    /// Smoothed transfer speed in bytes per second, measured from the live byte counter.
    @State private var speed: Double = 0
    @State private var sample: (date: Date, bytes: Int64)?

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
                    text += " \u{2022} " + Self.duration(Double(left) / speed) + " left"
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

    private var statusColor: Color {
        item.status == .failed ? Color.red : Theme.textSecondary
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: DownloadFormat.icon(for: item.fileName))
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(Theme.accent)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.background))

            VStack(alignment: .leading, spacing: 4) {
                Text(item.fileName)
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
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                if let url = downloads.fileURL(for: item) { onOpen(url) }
            }

            actionButton
        }
        .padding(.vertical, 4)
        .contextMenu { menu }
        .onChange(of: downloads.receivedBytes(item)) { bytes in
            updateSpeed(bytes)
        }
        .onChange(of: item.status) { _ in
            speed = 0
            sample = nil
        }
    }

    // MARK: Speed / ETA

    private func updateSpeed(_ bytes: Int64) {
        guard item.status == .downloading else { return }
        let now = Date()
        guard let last = sample else {
            sample = (now, bytes)
            return
        }
        let dt = now.timeIntervalSince(last.date)
        guard dt >= 0.8 else { return }
        let instant = Double(max(0, bytes - last.bytes)) / dt
        speed = speed == 0 ? instant : speed * 0.7 + instant * 0.3
        sample = (now, bytes)
    }

    private static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(max(1, s))s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }

    @ViewBuilder
    private var actionButton: some View {
        if item.status.canPause {
            circleButton("pause.circle.fill") { downloads.pause(item.id) }
        } else if item.status.canResume {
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
        if let url = downloads.fileURL(for: item) {
            Button {
                onOpen(url)
            } label: {
                Label("Open", systemImage: "eye")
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
