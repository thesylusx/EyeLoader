import SwiftUI

// MARK: - Source handed to the player

/// What the player's download button needs: the detector of the tab and which video the page was playing.
struct PlayerDownloadSource {
    let detector: MediaDetector
    let src: URL?
    let duration: Double
}

// MARK: - Labels

extension DetectedMedia {
    /// Size of the saved file: the real size when known, else bit rate x length (streams, so only an estimate).
    var estimatedBytes: Int64 {
        if bytes > 0 { return bytes }
        if bandwidth > 0 && duration > 0 { return Int64(Double(bandwidth) / 8.0 * duration) }
        return -1
    }

    /// "1080p · ≈ 245 MB"
    var choiceLabel: String {
        var text = qualityLabel
        let size = estimatedBytes
        if size > 0 { text += " · " + (bytes > 0 ? "" : "≈ ") + DownloadFormat.bytes(size) }
        return text
    }
}

// MARK: - Which qualities does the playing video have?

extension MediaDetector {
    /// Every quality of the video that is playing, best first, one entry per quality. Previews / short ad clips are
    /// never the main video. `src` / `duration` are what the page's own <video> reported (both optional).
    func qualityChoices(src: URL?, duration: Double) -> [DetectedMedia] {
        let all = items

        // The page's own address is one of the detected entries (direct file, or the master playlist of a stream).
        if let src = src,
           let hit = all.first(where: { ($0.url == src || $0.masterURL == src) && !$0.isAudio && $0.state == .ready }) {
            if hit.kind == .hls, let sid = hit.streamID {
                let list = MediaDetector.readyVideos(all.filter { $0.streamID == sid })
                if !list.isEmpty { return MediaDetector.ladder(list) }
            } else if hit.kind == .file {
                return MediaDetector.ladder(MediaDetector.sameVideo(as: hit, in: all))
            }
        }

        // HLS: the stream with the same length as the playing video, else the first group (main video first).
        let groups = MediaStreamGroup.groups(from: all)
        if var group = groups.first {
            if duration > 1,
               let near = groups.filter({ $0.duration > 0 })
                   .min(by: { abs($0.duration - duration) < abs($1.duration - duration) }),
               abs(near.duration - duration) < 3 {
                group = near
            }
            let list = MediaDetector.readyVideos(group.items)
            if !list.isEmpty { return MediaDetector.ladder(list) }
        }

        // Plain files: the main (playing / longest / not a preview) video and its other qualities.
        let files = all.filter { $0.kind == .file && !$0.isAudio && $0.state == .ready }
        guard !files.isEmpty else { return [] }
        let previews = MediaRanking.previewIDs(in: files)
        guard let main = MediaRanking.sortedVideos(files, previews: previews).first else { return [] }
        return MediaDetector.ladder(MediaDetector.sameVideo(as: main, in: files))
    }

    /// Starts one quality. A stream whose sound is a separate stream also gets that sound saved (otherwise the
    /// video would be silent).
    func startQuality(_ video: DetectedMedia) {
        download(video)
        var withSound = false
        // The note is set by the playlist reader for qualities without their own sound (see applyPlaylist).
        if video.kind == .hls, video.note?.hasPrefix("Video only") == true, let sid = video.streamID,
           let audio = items.first(where: { $0.streamID == sid && $0.isAudio && $0.state == .ready }) {
            download(audio)
            withSound = true
        }
        DownloadManager.shared.showToast("Downloading " + video.choiceLabel + (withSound ? " + sound" : ""))
    }

    /// Highest quality of the playing video, started at once.
    func downloadBest(src: URL?, duration: Double) {
        guard let best = qualityChoices(src: src, duration: duration).first else {
            DownloadManager.shared.showToast("No downloadable video found on this page yet")
            return
        }
        startQuality(best)
    }

    fileprivate static func readyVideos(_ list: [DetectedMedia]) -> [DetectedMedia] {
        list.filter { !$0.isAudio && $0.state == .ready }
    }

    /// Other qualities of the same plain-file video: same address or (nearly) the same length.
    fileprivate static func sameVideo(as main: DetectedMedia, in list: [DetectedMedia]) -> [DetectedMedia] {
        list.filter { item in
            guard item.kind == .file, !item.isAudio, item.state == .ready else { return false }
            if item.id == main.id || item.url == main.url { return true }
            if main.duration > 0 && item.duration > 0 { return abs(main.duration - item.duration) <= 1.5 }
            return false
        }
    }

    /// One entry per quality (the bigger one when two have the same height), best first. Without a height on every
    /// entry the bit rate decides, otherwise an entry without a height would end up below 144p.
    fileprivate static func ladder(_ list: [DetectedMedia]) -> [DetectedMedia] {
        var chosen: [String: DetectedMedia] = [:]
        var order: [String] = []
        for item in list {
            let key = item.sortHeight > 0 ? "h\(item.sortHeight)" : "u\(item.url.absoluteString)"
            if let current = chosen[key] {
                if (item.bandwidth, item.estimatedBytes) > (current.bandwidth, current.estimatedBytes) {
                    chosen[key] = item
                }
            } else {
                chosen[key] = item
                order.append(key)
            }
        }
        let unique = order.compactMap { chosen[$0] }
        let heightsKnown = unique.allSatisfy { $0.sortHeight > 0 }
        return unique.sorted { a, b in
            heightsKnown
                ? (a.sortHeight, a.bandwidth, a.estimatedBytes) > (b.sortHeight, b.bandwidth, b.estimatedBytes)
                : (a.bandwidth, a.sortHeight, a.estimatedBytes) > (b.bandwidth, b.sortHeight, b.estimatedBytes)
        }
    }
}

// MARK: - Download control

/// Download control of the player and of the "video is playing" bar: tapping the button saves the highest quality at
/// once, the arrow next to it lists every quality (with size) to pick a smaller file.
struct QualityDownloadControl: View {
    @ObservedObject var detector: MediaDetector
    let src: URL?
    let duration: Double
    var tint: Color = .primary
    /// The quality list opens (the player keeps its controls on screen meanwhile).
    var onOpenPicker: () -> Void = {}
    /// The tap / the list is finished.
    var onDone: () -> Void = {}

    @State private var picking = false

    var body: some View {
        let choices = detector.qualityChoices(src: src, duration: duration)
        HStack(spacing: 4) {
            Button {
                detector.downloadBest(src: src, duration: duration)
                onDone()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.to.line")
                    if let best = choices.first, best.sortHeight > 0 {
                        Text("\(best.sortHeight)p")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            .accessibilityLabel("Download highest quality")

            Button {
                onOpenPicker()
                picking = true
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 22, height: 28)
            }
            .accessibilityLabel("Choose download quality")
        }
        .foregroundColor(tint)
        .confirmationDialog("Download quality", isPresented: $picking, titleVisibility: .visible) {
            ForEach(choices) { item in
                Button {
                    detector.startQuality(item)
                } label: {
                    Text(rowText(item, best: choices.first))
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            if choices.isEmpty { Text("No downloadable video found on this page yet") }
        }
        .onChange(of: picking) { open in
            if !open { onDone() }
        }
    }

    private func rowText(_ item: DetectedMedia, best: DetectedMedia?) -> String {
        item.id == best?.id ? item.choiceLabel + " · best" : item.choiceLabel
    }
}
