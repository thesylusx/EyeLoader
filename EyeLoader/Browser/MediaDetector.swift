import Foundation
import WebKit

// MARK: - Request context

/// Referer / User-Agent / cookies of the tab, used when the app itself requests playlists, segments or file sizes
/// (so protected CDNs answer like they do to the page).
struct MediaRequestContext {
    var referer: URL?
    var userAgent: String?
    var cookies: [HTTPCookie]

    func headers(for url: URL, referer override: URL? = nil) -> [String: String] {
        var h: [String: String] = [:]
        if let r = override ?? referer { h["Referer"] = r.absoluteString }
        if let ua = userAgent, !ua.isEmpty { h["User-Agent"] = ua }
        if let c = DownloadManager.cookieHeader(for: url, cookies: cookies) { h["Cookie"] = c }
        return h
    }
}

// MARK: - Model

/// One downloadable thing found on the page: a video / audio file, or one quality of an HLS stream.
struct DetectedMedia: Identifiable, Equatable {
    enum Kind { case file, hls, dash }
    enum State: Equatable { case ready, resolving, unsupported(String) }

    let id = UUID()
    var url: URL
    var kind: Kind
    var isAudio = false
    var width = 0
    var height = 0
    /// bits per second (HLS variants)
    var bandwidth = 0
    var bytes: Int64 = -1
    var duration: Double = 0
    var pageTitle = ""
    var pageURL: URL?
    var state: State = .ready
    var note: String?
    /// The page's player is playing this right now (reported by the page script).
    var isPlaying = false
    /// Visible on-screen area (px²) of the <video> element, 0 when unknown. Tiny = thumbnail / hover preview.
    var area = 0
    /// HLS: every quality / audio entry that came from the same playlist shares this id (= one stream).
    var streamID: UUID?
    /// HLS: the master playlist this quality came from (the in-app player plays that, so sound + quality switching work).
    var masterURL: URL?
    /// Added to the saved file name when several streams were found ("stream 2"), so they cannot be mixed up.
    var nameTag = ""

    private static let knownExtensions: Set<String> = [
        "mp4", "m4v", "mov", "webm", "mkv", "mp3", "m4a", "aac", "ogg", "opus", "flac", "wav"
    ]

    /// Extensions that must never be doubled up in a saved file name.
    private static let strippableExtensions: Set<String> = DetectedMedia.knownExtensions.union(["ts", "m3u8", "mpd"])

    /// Host + path without query / fragment: the same playlist can come back with another token in the query.
    var pathKey: String { Self.pathKey(url) }

    static func pathKey(_ url: URL) -> String {
        (url.host?.lowercased() ?? "") + url.path
    }

    /// Extension used when the file is saved (files only).
    var saveExtension: String {
        let ext = url.pathExtension.lowercased()
        if Self.knownExtensions.contains(ext) { return ext }
        return isAudio ? "m4a" : "mp4"
    }

    var formatLabel: String {
        switch kind {
        case .file: return saveExtension.uppercased()
        case .hls: return "HLS"
        case .dash: return "DASH"
        }
    }

    /// Height from the player, the playlist or a hint in the address ("..._720p.mp4").
    var sortHeight: Int {
        if height > 0 { return height }
        return Self.heightHint(in: url.absoluteString) ?? 0
    }

    var qualityLabel: String {
        if isAudio { return "Audio" }
        if sortHeight > 0 { return "\(sortHeight)p" }
        if bandwidth > 0 { return String(format: "%.1f Mbps", Double(bandwidth) / 1_000_000) }
        return "Unknown quality"
    }

    var detail: String {
        var bits: [String] = []
        if bytes > 0 { bits.append(DownloadFormat.bytes(bytes)) }
        if duration > 0 { bits.append(Self.clock(duration)) }
        if bandwidth > 0 { bits.append(String(format: "%.1f Mbps", Double(bandwidth) / 1_000_000)) }
        if let host = url.host { bits.append(host) }
        return bits.joined(separator: " · ")
    }

    /// "Page title - 720p.mp4" ("Page title - 720p (stream 2).ts" when several streams were found).
    /// A media extension already at the end of the title (or doubled) is removed first, so the result never
    /// ends in ".mp4.mp4".
    func fileName(ext: String) -> String {
        var base = Self.strippingExtension(pageTitle)
        if base.isEmpty || base == "New Tab" { base = url.host ?? "video" }
        if base.count > 80 { base = String(base.prefix(80)) }
        if !isAudio && sortHeight > 0 { base += " - \(sortHeight)p" }
        if !nameTag.isEmpty { base += " (\(nameTag))" }
        let cleanExt = ext.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        let name = Self.strippingExtension(DownloadManager.sanitize(base))
        return cleanExt.isEmpty ? name : name + "." + cleanExt
    }

    /// Removes every media extension at the end of `text` ("clip.mp4.mp4" -> "clip").
    static func strippingExtension(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let dot = s.lastIndex(of: "."),
              strippableExtensions.contains(s[s.index(after: dot)...].lowercased()) {
            s = String(s[..<dot]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    static func heightHint(in text: String) -> Int? {
        let pattern = "(?<![0-9a-zA-Z])(2160|1440|1080|720|576|540|480|360|240|144)[pP](?![0-9a-zA-Z])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return Int(text[r])
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Streams (several HLS streams on one page)

/// All qualities (and separate audio) of ONE HLS stream. A page can play several streams: the real video plus short
/// ad clips. The sheet shows one group per stream with its length, so the right one can be picked.
struct MediaStreamGroup: Identifiable {
    enum Role { case none, main, shortClip }

    let id: UUID
    /// 1, 2, 3 ... in the order the streams were found on the page.
    let number: Int
    /// Video qualities (best first), then separate audio.
    var items: [DetectedMedia]
    /// Seconds, 0 while unknown.
    var duration: Double
    var role: Role = .none
    /// The page's player is playing this stream right now.
    var isPlaying = false

    var isResolving: Bool { items.contains { $0.state == .resolving } }

    var title: String {
        if duration > 0 { return "Stream \(number) · \(DetectedMedia.clock(duration))" }
        return "Stream \(number) · " + (isResolving ? "checking length…" : "length unknown")
    }

    var roleText: String? {
        switch role {
        case .none: return isPlaying ? "Playing now" : nil
        case .main: return isPlaying ? "Playing now · main video" : "Longest · likely the main video"
        case .shortClip: return "Short clip · probably an ad or preview"
        }
    }

    /// Groups the readable HLS streams. Streams that could not be read stay in the plain list with their warning.
    /// Order: real videos before short clips, the playing stream first, then longest. Roles are only set when at
    /// least two streams have a known length.
    static func groups(from all: [DetectedMedia]) -> [MediaStreamGroup] {
        var order: [UUID] = []
        var buckets: [UUID: [DetectedMedia]] = [:]
        for item in all where item.kind == .hls {
            guard let sid = item.streamID else { continue }
            if buckets[sid] == nil { order.append(sid) }
            buckets[sid, default: []].append(item)
        }

        var groups: [MediaStreamGroup] = []
        for sid in order {
            guard let list = buckets[sid] else { continue }
            let videos = list.filter { !$0.isAudio }
            let readable = videos.contains { item in
                if case .unsupported = item.state { return false }
                return true
            }
            guard readable else { continue }
            // Best quality first. Without a height on every entry the bit rate is the safer measure.
            let heightsKnown = videos.allSatisfy { $0.sortHeight > 0 }
            let sorted = videos.sorted { a, b in
                heightsKnown
                    ? (a.sortHeight, a.bandwidth) > (b.sortHeight, b.bandwidth)
                    : (a.bandwidth, a.sortHeight) > (b.bandwidth, b.sortHeight)
            }
            var group = MediaStreamGroup(id: sid,
                                         number: groups.count + 1,
                                         items: sorted + list.filter { $0.isAudio },
                                         duration: list.map { $0.duration }.max() ?? 0)
            group.isPlaying = videos.contains { $0.isPlaying }
            groups.append(group)
        }

        let longest = groups.map { $0.duration }.max() ?? 0
        if groups.filter({ $0.duration > 0 }).count >= 2 {
            let isShort: (Double) -> Bool = { $0 > 0 && $0 <= 90 && $0 < longest / 3 }
            let hasShort = groups.contains { isShort($0.duration) }
            for i in groups.indices where groups[i].duration > 0 {
                if isShort(groups[i].duration) {
                    groups[i].role = .shortClip
                } else if groups[i].duration == longest && hasShort {
                    groups[i].role = .main
                }
            }
        }
        groups.sort { a, b in
            let ka = (a.role == .shortClip ? 0 : 1, a.isPlaying ? 1 : 0, a.duration, -a.number)
            let kb = (b.role == .shortClip ? 0 : 1, b.isPlaying ? 1 : 0, b.duration, -b.number)
            return ka > kb
        }
        return groups
    }
}

// MARK: - Ranking (plain file list)

/// Dedupes identical files, finds short previews and orders the plain list: the main / playing video first,
/// highest quality first inside it, short previews last.
enum MediaRanking {
    /// Merges identical files (same address, or same size / quality / length from another address).
    static func unique(_ list: [DetectedMedia]) -> [DetectedMedia] {
        var out: [DetectedMedia] = []
        for item in list {
            if let i = out.firstIndex(where: { same($0, item) }) {
                if item.isPlaying { out[i].isPlaying = true }
                out[i].area = max(out[i].area, item.area)
                if out[i].duration == 0 { out[i].duration = item.duration }
                if out[i].bytes <= 0 { out[i].bytes = item.bytes }
                if item.height > out[i].height { out[i].height = item.height; out[i].width = item.width }
            } else {
                out.append(item)
            }
        }
        return out
    }

    private static func same(_ a: DetectedMedia, _ b: DetectedMedia) -> Bool {
        guard a.kind == .file, b.kind == .file, a.isAudio == b.isAudio else { return false }
        if a.url == b.url { return true }
        guard a.sortHeight == b.sortHeight else { return false }
        if a.duration > 0, b.duration > 0, abs(a.duration - b.duration) > 1 { return false }
        if a.bytes > 0, b.bytes > 0 { return a.bytes == b.bytes }
        // Same path with another query string (signed links): only trusted for real file names.
        guard !a.url.pathExtension.isEmpty else { return false }
        return (a.url.host ?? "") + a.url.path == (b.url.host ?? "") + b.url.path
    }

    /// Short clips (<= 90 s and under a third of the longest video) or small thumbnail players next to a much
    /// bigger one. These must not be presented as the main video.
    static func previewIDs(in list: [DetectedMedia]) -> Set<UUID> {
        let vids = list.filter { !$0.isAudio }
        let longest = vids.map { $0.duration }.max() ?? 0
        let maxArea = vids.map { $0.area }.max() ?? 0
        var out = Set<UUID>()
        for v in vids {
            let shortClip = v.duration > 0 && v.duration <= 90 && longest > 0 && v.duration < longest / 3
            let thumbnail = !v.isPlaying && v.area > 0 && maxArea >= v.area * 5
            if shortClip || thumbnail { out.insert(v.id) }
        }
        return out
    }

    /// Previews last; then the playing video (and other qualities of the same length); then highest quality.
    static func sortedVideos(_ list: [DetectedMedia], previews: Set<UUID>) -> [DetectedMedia] {
        let playingLengths = list.filter { $0.isPlaying && $0.duration > 0 }.map { $0.duration }
        func isMain(_ v: DetectedMedia) -> Bool {
            if v.isPlaying { return true }
            return v.duration > 0 && playingLengths.contains { abs($0 - v.duration) <= 1.5 }
        }
        return list.sorted { a, b in
            let ka = (previews.contains(a.id) ? 0 : 1, isMain(a) ? 1 : 0, a.sortHeight, a.bandwidth)
            let kb = (previews.contains(b.id) ? 0 : 1, isMain(b) ? 1 : 0, b.sortHeight, b.bandwidth)
            return ka > kb
        }
    }
}

// MARK: - Page script

/// Runs in every frame at document start. Reports video / audio files, HLS (.m3u8) and DASH (.mpd) addresses seen in
/// <video> / <audio> elements and in fetch / XHR calls, plus the real size, visible area and play state of the
/// player. For blob: players (hls.js / MediaSource) no address is visible, but the length and play state are
/// reported, so the stream with the same length can be marked as "playing now".
private let mediaDetectorScript = #"""
(function () {
  if (window.__eyeMediaHook) return;
  window.__eyeMediaHook = true;
  var seen = {};
  function post(o) {
    try { window.webkit.messageHandlers.eyeMedia.postMessage(o); } catch (e) {}
  }
  function abs(u) {
    try { return new URL(u, document.baseURI).href; } catch (e) { return null; }
  }
  function classify(u) {
    if (!u) return null;
    var p;
    try { p = new URL(u).pathname.toLowerCase(); } catch (e) { return null; }
    var i = p.lastIndexOf('.');
    if (i < 0) return null;
    var e = p.substring(i + 1);
    if (e === 'm3u8') return 'hls';
    if (e === 'mpd') return 'dash';
    if (['mp4', 'm4v', 'mov', 'webm', 'mkv'].indexOf(e) >= 0) return 'video';
    if (['mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'wav'].indexOf(e) >= 0) return 'audio';
    return null;
  }
  function report(u, kind, extra) {
    if (!u || u.indexOf('http') !== 0) return;
    var key = u + '|' + ((extra && extra.h) || 0) + '|' + ((extra && extra.d) ? 1 : 0) + '|' + ((extra && extra.p) ? 1 : 0);
    if (seen[key]) return;
    seen[key] = 1;
    var o = { url: u, kind: kind, page: location.href };
    if (extra) { for (var k in extra) { o[k] = extra[k]; } }
    post(o);
  }
  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function () {
      try {
        var a = arguments[0];
        var u = abs(typeof a === 'string' ? a : (a && a.url));
        var k = classify(u);
        if (k) report(u, k);
      } catch (e) {}
      return origFetch.apply(this, arguments);
    };
  }
  var origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (m, u) {
    try {
      var x = abs(u);
      var k = classify(x);
      if (k) report(x, k);
    } catch (e) {}
    return origOpen.apply(this, arguments);
  };
  function scan() {
    var els = document.querySelectorAll('video,audio');
    for (var i = 0; i < els.length; i++) {
      var v = els[i];
      var isAudio = v.tagName === 'AUDIO';
      var urls = [];
      if (v.currentSrc) urls.push(v.currentSrc);
      if (v.src) urls.push(v.src);
      var ss = v.querySelectorAll('source');
      for (var j = 0; j < ss.length; j++) { if (ss[j].src) urls.push(ss[j].src); }
      for (var n = 0; n < urls.length; n++) {
        var u = urls[n];
        if (u.indexOf('blob:') === 0) {
          var bx = { kind: 'blob', page: location.href };
          if (isFinite(v.duration) && v.duration > 0) { bx.d = v.duration; }
          bx.p = (!isAudio && !v.paused && !v.ended && v.readyState > 2) ? 1 : 0;
          var bkey = Math.round(bx.d || 0) + '|' + bx.p;
          if (v.__eyeBlobKey !== bkey) { v.__eyeBlobKey = bkey; post(bx); }
          continue;
        }
        var k = classify(u) || (isAudio ? 'audio' : 'video');
        var extra = { a: isAudio ? 1 : 0 };
        if (!isAudio && v.videoHeight) { extra.h = v.videoHeight; extra.w = v.videoWidth; }
        if (isFinite(v.duration) && v.duration > 0) { extra.d = v.duration; }
        extra.p = (!v.paused && !v.ended && v.readyState > 2) ? 1 : 0;
        if (!isAudio) {
          try {
            var r = v.getBoundingClientRect();
            var vw = Math.max(0, Math.min(r.right, window.innerWidth) - Math.max(r.left, 0));
            var vh = Math.max(0, Math.min(r.bottom, window.innerHeight) - Math.max(r.top, 0));
            extra.r = Math.round(vw * vh);
          } catch (e) {}
        }
        report(u, k, extra);
      }
    }
  }
  var timer = null;
  function schedule() {
    if (timer) return;
    timer = setTimeout(function () { timer = null; scan(); }, 400);
  }
  ['loadedmetadata', 'durationchange', 'play', 'playing', 'pause', 'ended', 'loadeddata', 'resize'].forEach(function (t) {
    document.addEventListener(t, schedule, true);
  });
  try {
    new MutationObserver(schedule).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['src'] });
  } catch (e) {}
  setInterval(scan, 3000);
})();
"""#

// MARK: - Message proxy

/// WKUserContentController keeps its handlers alive, so the handler only holds the detector weakly.
final class MediaMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var detector: MediaDetector?

    init(_ detector: MediaDetector) {
        self.detector = detector
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        detector?.receive(body)
    }
}

// MARK: - Detector

/// Collects the media of the current page of one tab. Cleared whenever the tab commits a new page.
final class MediaDetector: ObservableObject {
    static let handlerName = "eyeMedia"
    private static let maxItems = 40

    static var script: WKUserScript {
        WKUserScript(source: mediaDetectorScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }

    @Published private(set) var items: [DetectedMedia] = [] {
        didSet {
            if items.count != oldValue.count { onCountChange?(items.count) }
        }
    }
    /// The page plays through a blob: / MediaSource player: no direct address can be seen.
    @Published private(set) var blobSeen = false

    /// Length (seconds) of the blob: video that is playing right now, 0 when none. Used to find the HLS stream that
    /// belongs to it.
    private var blobPlayingDuration: Double = 0

    var onCountChange: ((Int) -> Void)?
    /// Provided by the tab: Referer / User-Agent / cookies.
    var contextProvider: ((@escaping (MediaRequestContext) -> Void) -> Void)?
    var titleProvider: (() -> String)?

    func reset() {
        if !items.isEmpty { items = [] }
        if blobSeen { blobSeen = false }
        blobPlayingDuration = 0
    }

    // MARK: Incoming messages (main thread)

    func receive(_ b: [String: Any]) {
        let kind = b["kind"] as? String ?? ""
        if kind == "blob" {
            blobSeen = true
            let d = (b["d"] as? NSNumber)?.doubleValue ?? 0
            let playing = ((b["p"] as? NSNumber)?.intValue ?? 0) == 1
            if playing && d > 0 {
                blobPlayingDuration = d
                refreshBlobPlayback()
            }
            return
        }
        guard let raw = b["url"] as? String, let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }

        let h = (b["h"] as? NSNumber)?.intValue ?? 0
        let w = (b["w"] as? NSNumber)?.intValue ?? 0
        let d = (b["d"] as? NSNumber)?.doubleValue ?? 0
        let audioFlag = ((b["a"] as? NSNumber)?.intValue ?? 0) == 1
        let playingFlag = (b["p"] as? NSNumber).map { $0.intValue == 1 }
        let area = (b["r"] as? NSNumber)?.intValue ?? 0

        // Same address again, the master playlist of a stream that was already split into qualities, or the same
        // playlist with another token in its query: only fill in details that arrived later (size, length, play
        // state, visible area). Without the path match a quality playlist that the player opens on its own
        // (usually the lowest one) would show up as a second, low-quality "stream".
        let isHLSMessage = kind == "hls"
        let incomingPath = DetectedMedia.pathKey(url)
        func matches(_ m: DetectedMedia) -> Bool {
            if m.url == url { return true }
            guard m.kind == .hls else { return false }
            if m.masterURL == url { return true }
            guard isHLSMessage else { return false }
            if m.pathKey == incomingPath { return true }
            if let master = m.masterURL, DetectedMedia.pathKey(master) == incomingPath { return true }
            return false
        }
        if let i = items.firstIndex(where: matches) {
            let sid = items[i].streamID
            let targets = items.indices.filter { $0 == i || (sid != nil && items[$0].streamID == sid) }
            for t in targets {
                var item = items[t]
                if item.kind == .file && h > item.height { item.height = h; item.width = w }
                if d > 0 && item.duration == 0 { item.duration = d }
                if let playing = playingFlag { item.isPlaying = playing }
                if area > 0 { item.area = area }
                if item != items[t] { items[t] = item }
            }
            return
        }
        guard items.count < Self.maxItems else { return }

        var item = DetectedMedia(url: url, kind: .file)
        item.height = h
        item.width = w
        item.duration = d
        item.isPlaying = playingFlag ?? false
        item.area = area
        item.pageURL = (b["page"] as? String).flatMap { URL(string: $0) }

        switch kind {
        case "hls":
            item.kind = .hls
            item.state = .resolving
            item.streamID = UUID()
            items.append(item)
            resolveHLS(item)
        case "dash":
            item.kind = .dash
            item.state = .unsupported("DASH (.mpd) streams can't be saved yet")
            items.append(item)
        default:
            item.isAudio = kind == "audio" || audioFlag
            items.append(item)
            probeSize(item)
        }
    }

    // MARK: Actions

    /// Starts the download of one entry (direct files use the download engine, HLS the segment downloader).
    func download(_ source: DetectedMedia) {
        guard source.state == .ready else { return }
        var item = source
        if item.pageTitle.isEmpty { item.pageTitle = titleProvider?() ?? "" }
        if item.kind == .hls {
            // Several streams on the page: put the stream number into the file name.
            let groups = MediaStreamGroup.groups(from: items)
            if groups.count >= 2,
               let group = groups.first(where: { g in g.items.contains(where: { $0.id == source.id }) }) {
                item.nameTag = "stream \(group.number)"
            }
        }
        withContext { ctx in
            switch item.kind {
            case .file:
                DownloadManager.shared.enqueue(url: item.url,
                                               suggestedName: item.fileName(ext: item.saveExtension),
                                               referer: item.pageURL ?? ctx.referer,
                                               userAgent: ctx.userAgent,
                                               cookies: ctx.cookies)
            case .hls:
                HLSDownloader.start(item, context: ctx)
            case .dash:
                break
            }
        }
    }

    // MARK: Helpers

    private func withContext(_ work: @escaping (MediaRequestContext) -> Void) {
        if let provider = contextProvider {
            provider(work)
        } else {
            work(MediaRequestContext(referer: nil, userAgent: nil, cookies: []))
        }
    }

    /// HEAD request for the file size (shown in the list). Silent when the server refuses.
    private func probeSize(_ item: DetectedMedia) {
        withContext { ctx in
            Task {
                var request = URLRequest(url: item.url, timeoutInterval: 15)
                request.httpMethod = "HEAD"
                for (key, value) in ctx.headers(for: item.url, referer: item.pageURL) {
                    request.setValue(value, forHTTPHeaderField: key)
                }
                guard let result = try? await URLSession.shared.data(for: request),
                      let http = result.1 as? HTTPURLResponse,
                      (200...299).contains(http.statusCode),
                      http.expectedContentLength > 0 else { return }
                let length = http.expectedContentLength
                await MainActor.run {
                    if let i = self.items.firstIndex(where: { $0.id == item.id }) {
                        self.items[i].bytes = length
                    }
                }
            }
        }
    }

    /// Reads the playlist: a master list becomes one entry per quality, a media list becomes one entry.
    private func resolveHLS(_ placeholder: DetectedMedia) {
        withContext { ctx in
            Task {
                let headers = ctx.headers(for: placeholder.url, referer: placeholder.pageURL)
                let text = await HLSPlaylist.fetchText(placeholder.url, headers: headers)
                await MainActor.run { self.applyPlaylist(text, for: placeholder) }
            }
        }
    }

    /// A master list only gives qualities, not the length. Reads one quality's playlist and gives its length to every
    /// entry of that stream, so short ad clips can be told apart from the main video.
    private func resolveDuration(streamID: UUID, url: URL, pageURL: URL?) {
        withContext { ctx in
            Task {
                let headers = ctx.headers(for: url, referer: pageURL)
                guard let text = await HLSPlaylist.fetchText(url, headers: headers),
                      text.contains("#EXTM3U"),
                      case .media(let media) = HLSPlaylist.parse(text, base: url),
                      !media.isLive, media.duration > 0 else { return }
                let seconds = media.duration
                await MainActor.run {
                    for i in self.items.indices where self.items[i].streamID == streamID {
                        self.items[i].duration = seconds
                    }
                    self.dropShadowedLoneStreams()
                    self.refreshBlobPlayback()
                }
            }
        }
    }

    /// A blob: player hides its address, but its length is known: the HLS stream with the same length is the one
    /// that is playing (every quality of it), all other HLS streams are not.
    private func refreshBlobPlayback() {
        guard blobPlayingDuration > 0 else { return }
        var matching = Set<UUID>()
        for item in items where item.kind == .hls && item.duration > 0 {
            if abs(item.duration - blobPlayingDuration) <= 2, let sid = item.streamID { matching.insert(sid) }
        }
        guard !matching.isEmpty else { return }
        for i in items.indices where items[i].kind == .hls {
            guard let sid = items[i].streamID else { continue }
            let playing = matching.contains(sid)
            if items[i].isPlaying != playing { items[i].isPlaying = playing }
        }
    }

    /// A quality playlist that the player opened on its own (usually the lowest quality, e.g. 144p) is the same
    /// video as a master stream with the same length on the same host: the lone entry is dropped and the master's
    /// qualities (1080p / 720p ...) stay. Its play state moves to the master stream.
    private func dropShadowedLoneStreams() {
        var streams: [UUID: [DetectedMedia]] = [:]
        for item in items where item.kind == .hls {
            if let sid = item.streamID { streams[sid, default: []].append(item) }
        }
        let masters = streams.filter { entry in entry.value.contains { $0.masterURL != nil } }
        guard !masters.isEmpty else { return }

        var drop = Set<UUID>()
        var playingTargets = Set<UUID>()
        for (sid, list) in streams where !list.contains(where: { $0.masterURL != nil }) {
            guard list.allSatisfy({ $0.state == .ready }),
                  let first = list.first, first.duration > 0, let host = first.url.host else { continue }
            guard let match = masters.first(where: { entry in
                guard let m = entry.value.first(where: { $0.duration > 0 }) else { return false }
                return abs(m.duration - first.duration) <= 1.5 && m.url.host == host
            }) else { continue }
            drop.insert(sid)
            if list.contains(where: { $0.isPlaying }) { playingTargets.insert(match.key) }
        }
        guard !drop.isEmpty else { return }
        items.removeAll { item in
            guard let sid = item.streamID else { return false }
            return drop.contains(sid)
        }
        if !playingTargets.isEmpty {
            for i in items.indices {
                if let sid = items[i].streamID, playingTargets.contains(sid), !items[i].isPlaying {
                    items[i].isPlaying = true
                }
            }
        }
    }

    private func applyPlaylist(_ text: String?, for placeholder: DetectedMedia) {
        guard let idx = items.firstIndex(where: { $0.id == placeholder.id }) else { return }
        guard let text = text, text.contains("#EXTM3U") else {
            items[idx].state = .unsupported("Could not read the stream playlist")
            return
        }
        switch HLSPlaylist.parse(text, base: placeholder.url) {
        case .master(let variants, let audios):
            var out: [DetectedMedia] = []
            var seen = Set<String>()
            // Best quality first. If some variants lack a RESOLUTION the bit rate decides, otherwise a 1080p entry
            // without a height could end up below 144p.
            let allHaveHeight = variants.allSatisfy { $0.height > 0 }
            let sorted = variants.sorted { a, b in
                allHaveHeight
                    ? (a.height, a.bandwidth) > (b.height, b.bandwidth)
                    : (a.bandwidth, a.height) > (b.bandwidth, b.height)
            }
            // Play state / area / length that the page already reported for the placeholder carry over.
            let current = items[idx]
            for v in sorted {
                let key = "\(v.height)-\(v.bandwidth)-\(v.url.absoluteString)"
                if !seen.insert(key).inserted { continue }
                var m = DetectedMedia(url: v.url, kind: .hls)
                m.width = v.width
                m.height = v.height
                m.bandwidth = v.bandwidth
                m.pageURL = placeholder.pageURL
                m.pageTitle = placeholder.pageTitle
                m.streamID = placeholder.streamID
                m.masterURL = placeholder.url
                m.duration = current.duration
                m.isPlaying = current.isPlaying
                m.area = current.area
                let codecs = v.codecs.lowercased()
                m.isAudio = v.height == 0 && codecs.contains("mp4a")
                    && !codecs.contains("avc") && !codecs.contains("hvc") && !codecs.contains("hev")
                if v.audioGroup != nil && !audios.isEmpty && !m.isAudio {
                    m.note = "Video only: the sound is a separate stream (see Audio)"
                }
                out.append(m)
            }
            var seenAudio = Set<URL>()
            for a in audios where seenAudio.insert(a.url).inserted {
                var m = DetectedMedia(url: a.url, kind: .hls)
                m.isAudio = true
                m.note = a.name
                m.pageURL = placeholder.pageURL
                m.pageTitle = placeholder.pageTitle
                m.streamID = placeholder.streamID
                m.masterURL = placeholder.url
                out.append(m)
            }
            if out.isEmpty {
                items[idx].state = .unsupported("No streams found in the playlist")
            } else {
                // The player often loads one quality playlist before this list is read: that lone entry is the
                // same video, not another stream. Matched by address or by path (the token in the query may
                // differ). Its play state and length move to the full list.
                let urls = Set(out.map { $0.url })
                let paths = Set(out.map { $0.pathKey })
                let stale = items.filter {
                    $0.id != placeholder.id && $0.kind == .hls && (urls.contains($0.url) || paths.contains($0.pathKey))
                }
                if stale.contains(where: { $0.isPlaying }) {
                    for k in out.indices { out[k].isPlaying = true }
                }
                let staleDuration = stale.map { $0.duration }.max() ?? 0
                if staleDuration > 0 {
                    for k in out.indices where out[k].duration == 0 { out[k].duration = staleDuration }
                }
                let staleIDs = Set(stale.map { $0.id })
                items.removeAll { staleIDs.contains($0.id) }
                guard let at = items.firstIndex(where: { $0.id == placeholder.id }) else { return }
                items.remove(at: at)
                items.insert(contentsOf: out, at: at)
                if let sid = placeholder.streamID,
                   let probe = out.first(where: { !$0.isAudio }) ?? out.first {
                    resolveDuration(streamID: sid, url: probe.url, pageURL: placeholder.pageURL)
                }
                dropShadowedLoneStreams()
                refreshBlobPlayback()
            }
        case .media(let media):
            if let first = media.segments.first,
               ["vtt", "webvtt", "srt"].contains(first.url.pathExtension.lowercased()) {
                // Subtitle playlist: not a video stream.
                items.remove(at: idx)
            } else if media.isLive {
                items[idx].state = .unsupported("Live streams can't be saved")
            } else if let why = media.unsupported {
                items[idx].state = .unsupported(why)
            } else {
                items[idx].state = .ready
                items[idx].duration = media.duration
                dropShadowedLoneStreams()
                refreshBlobPlayback()
            }
        }
    }
}
