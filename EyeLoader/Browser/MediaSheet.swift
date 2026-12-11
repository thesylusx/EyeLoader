import SwiftUI

/// Bottom sheet from the address-bar button: lists the video / audio found on the page with quality labels.
struct MediaSheet: View {
    @ObservedObject var detector: MediaDetector
    @Environment(\.dismiss) private var dismiss

    private var videos: [DetectedMedia] {
        detector.items
            .filter { !$0.isAudio }
            .sorted { ($0.sortHeight, $0.bandwidth) > ($1.sortHeight, $1.bandwidth) }
    }

    private var audios: [DetectedMedia] {
        detector.items.filter { $0.isAudio }
    }

    var body: some View {
        NavigationStack {
            List {
                if detector.items.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No video or audio found yet")
                                .font(.headline)
                            Text("Start playing the video on the page, then open this list again.")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                if !videos.isEmpty {
                    Section("Video") {
                        ForEach(videos) { item in row(item) }
                    }
                }
                if !audios.isEmpty {
                    Section("Audio") {
                        ForEach(audios) { item in row(item) }
                    }
                }
                if detector.blobSeen {
                    Section {
                        Text("This page also plays through a protected or blob: player. Its real stream address is hidden, so it cannot be listed here.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Video & Audio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ item: DetectedMedia) -> some View {
        Button {
            detector.download(item)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.isAudio ? "music.note" : "film")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(item.qualityLabel) · \(item.formatLabel)")
                        .font(.headline)
                        .foregroundColor(Theme.textPrimary)
                    Text(item.detail)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    if let note = item.note {
                        Text(note)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if case .unsupported(let why) = item.state {
                        Text(why)
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                Spacer(minLength: 8)
                trailing(item)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.state != .ready)
    }

    @ViewBuilder
    private func trailing(_ item: DetectedMedia) -> some View {
        switch item.state {
        case .ready:
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 26))
                .foregroundColor(Theme.accent)
        case .resolving:
            ProgressView()
        case .unsupported:
            Image(systemName: "exclamationmark.triangle")
                .foregroundColor(.orange)
        }
    }
}
