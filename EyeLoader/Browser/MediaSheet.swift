import SwiftUI

/// Bottom sheet from the address-bar button: lists the video / audio found on the page with quality labels.
/// The playing / main video comes first (highest quality on top), identical clips are merged and short previews are
/// marked and put last. When the page plays several HLS streams (the real video plus short ad clips), each stream
/// gets its own section with its length so the right one can be picked.
struct MediaSheet: View {
    @ObservedObject var detector: MediaDetector
    @Environment(\.dismiss) private var dismiss

    /// Identical files merged into one entry.
    private var uniqueItems: [DetectedMedia] {
        MediaRanking.unique(detector.items)
    }

    private var previews: Set<UUID> {
        MediaRanking.previewIDs(in: uniqueItems)
    }

    private var videos: [DetectedMedia] {
        MediaRanking.sortedVideos(uniqueItems.filter { !$0.isAudio }, previews: previews)
    }

    private var audios: [DetectedMedia] {
        uniqueItems.filter { $0.isAudio }
    }

    private var groups: [MediaStreamGroup] {
        MediaStreamGroup.groups(from: detector.items)
    }

    /// Two or more readable HLS streams: show them stream by stream.
    private var multiStream: Bool { groups.count >= 2 }

    private var groupedIDs: Set<UUID> {
        Set(groups.flatMap { $0.items.map { $0.id } })
    }

    /// Video entries shown in the plain list (all of them, or - with several streams - the ones outside the groups).
    private var plainVideos: [DetectedMedia] {
        guard multiStream else { return videos }
        let grouped = groupedIDs
        return videos.filter { !grouped.contains($0.id) }
    }

    private var plainAudios: [DetectedMedia] {
        guard multiStream else { return audios }
        let grouped = groupedIDs
        return audios.filter { !grouped.contains($0.id) }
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
                if multiStream {
                    Section {
                        Text("\(groups.count) streams found on this page. A short clip is usually an ad or preview: pick the playing stream or the one with the full length, then a quality.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.items) { item in row(item, showTag: false) }
                        } header: {
                            streamHeader(group)
                        }
                    }
                }
                if !plainVideos.isEmpty {
                    Section(multiStream ? "Other video" : "Video") {
                        ForEach(plainVideos) { item in row(item) }
                    }
                }
                if !plainAudios.isEmpty {
                    Section("Audio") {
                        ForEach(plainAudios) { item in row(item) }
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
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface))
                    }
                    .accessibilityLabel("Close Video and Audio")
                }
            }
        }
    }

    @ViewBuilder
    private func streamHeader(_ group: MediaStreamGroup) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.textPrimary)
            if let tag = group.roleText {
                Text(tag)
                    .font(.caption)
                    .foregroundColor(group.role == .shortClip ? .orange : Theme.accent)
            }
        }
        .textCase(nil)
    }

    @ViewBuilder
    private func row(_ item: DetectedMedia, showTag: Bool = true) -> some View {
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
                    if showTag, !item.isAudio {
                        if previews.contains(item.id) {
                            Text("Short preview · probably not the main video")
                                .font(.caption)
                                .foregroundColor(.orange)
                        } else if item.isPlaying {
                            Text("Playing now")
                                .font(.caption)
                                .foregroundColor(Theme.accent)
                        }
                    }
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
