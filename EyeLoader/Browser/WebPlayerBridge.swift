import SwiftUI
import WebKit

/// One "open this web video in the custom player" request (shown as a full-screen cover by the tab's screen).
struct StreamPlayRequest: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    let headers: [String: String]
    let startAt: Double
    let pageWasPlaying: Bool
    /// Address / length the page's own <video> reported: tells the player's download button which video this is.
    var pageSrc: URL? = nil
    var pageDuration: Double = 0
}

// MARK: - Page script

/// Runs in every frame at document start. Reports whether a video is playing (for the bar) and hands videos to the
/// custom player: the bar's "open in player" button, the page's own fullscreen button (webkitEnterFullscreen,
/// requestFullscreen) and the native control's fullscreen button (webkitbeginfullscreen). The iOS native player is
/// never shown while the app can play the video itself; when it cannot (no readable address, formats AVPlayer does
/// not know) the page's own fullscreen runs as before.
private let playerHookScript = #"""
(function () {
  if (window.__eyePlayerHook) return;
  window.__eyePlayerHook = true;
  var fid = Math.random().toString(36).slice(2);
  var current = null;
  var pending = null;
  var lastSig = null;
  var timer = null;
  function post(o) {
    o.fid = fid;
    try { window.webkit.messageHandlers.eyePlayer.postMessage(o); } catch (e) {}
  }
  function srcOf(v) {
    var u = v.currentSrc || v.src || '';
    if (!u) { var s = v.querySelector('source'); if (s && s.src) u = s.src; }
    return u;
  }
  function usable(v) {
    if (v.loop) return false;
    var d = v.duration;
    if (isFinite(d) && d > 0 && d < 3) return false;
    var r = v.getBoundingClientRect();
    return r.width >= 120 && r.height >= 70;
  }
  // by: 'bar' = the bar's button, 'fs' = the page asked for fullscreen, 'native' = the native control's button.
  function take(v, fallback, by) {
    if (!v || Date.now() < (v.__eyeSkip || 0)) return false;
    if (by !== 'bar' && v.loop) return false;
    current = v;
    pending = fallback || null;
    var t = 0;
    try { t = v.currentTime || 0; } catch (e) {}
    post({ kind: 'open', by: by, src: srcOf(v), page: location.href, title: document.title, t: t,
           d: isFinite(v.duration) ? v.duration : 0, playing: !v.paused && !v.ended });
    return true;
  }
  // Native side could not open the custom player: the page's own fullscreen runs after all.
  window.__eyeFallback = function () {
    var f = pending;
    pending = null;
    if (f) f();
  };
  // Successful native handoff: discard the page-fullscreen fallback.
  window.__eyeConfirm = function () { pending = null; };
  // Hands the video over: returns its exact position (so the custom player starts there), pauses it and leaves
  // any native fullscreen. -1 = no video known in this frame.
  window.__eyeTaken = function () {
    var v = current;
    if (!v) return null;
    var t = -1;
    var wasPlaying = !v.paused && !v.ended;
    try { t = v.currentTime || 0; } catch (e) {}
    if (!isFinite(t) || t < 0) return { time: -1, playing: wasPlaying };
    try { if (v.dataset) v.dataset.elHeld = '1'; } catch (e) {}
    try { v.pause(); } catch (e) {}
    try { if (v.webkitDisplayingFullscreen && v.webkitExitFullscreen) v.webkitExitFullscreen(); } catch (e) {}
    try {
      var fe = document.fullscreenElement || document.webkitFullscreenElement;
      if (fe) { (document.exitFullscreen || document.webkitExitFullscreen).call(document); }
    } catch (e) {}
    return { time: t, playing: wasPlaying };
  };
  window.__eyeOpenPlaying = function () {
    if (current) take(current, null, 'bar');
  };

  // The <video> a fullscreen request is about: the element itself, or the player box around it.
  function videoIn(el) {
    if (!el) return null;
    if (el.tagName === 'VIDEO') return el;
    if (!el.querySelector) return null;
    var vs = el.querySelectorAll('video'), pick = null;
    for (var i = 0; i < vs.length; i++) {
      if (!pick || (!vs[i].paused && pick.paused)) pick = vs[i];
    }
    return pick;
  }
  function wrap(proto, name) {
    var orig;
    try { orig = proto[name]; } catch (e) { return; }
    if (typeof orig !== 'function' || orig.__eyeWrapped) return;
    var isRequest = /equest/.test(name);
    var wrapped = function () {
      var self = this, args = arguments, v = null;
      try {
        if (self !== document.documentElement && self !== document.body) v = videoIn(self);
      } catch (e) {}
      if (v && take(v, function () {
        v.__eyeSkip = Date.now() + 2500;
        return orig.apply(self, args);
      }, 'fs')) {
        return isRequest ? Promise.resolve() : undefined;
      }
      return orig.apply(self, args);
    };
    wrapped.__eyeWrapped = true;
    try { proto[name] = wrapped; } catch (e) {}
  }
  try {
    wrap(HTMLVideoElement.prototype, 'webkitEnterFullscreen');
    wrap(HTMLVideoElement.prototype, 'webkitEnterFullScreen');
    ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen'].forEach(function (n) {
      wrap(Element.prototype, n);
    });
  } catch (e) {}
  // The native control's own fullscreen button cannot be stopped in advance: the native presentation is closed
  // again from the native side and the custom player opens instead.
  document.addEventListener('webkitbeginfullscreen', function (e) {
    var v = e.target;
    if (v && v.tagName === 'VIDEO') take(v, null, 'native');
  }, true);

  function report() {
    timer = null;
    var vs = document.querySelectorAll('video'), playing = null;
    for (var i = 0; i < vs.length; i++) {
      var v = vs[i];
      if (!v.paused && !v.ended && v.readyState > 2 && usable(v)) { playing = v; break; }
    }
    var sig = playing ? '1' : '0';
    if (playing) current = playing;
    if (sig === lastSig) return;
    lastSig = sig;
    post({ kind: 'state', playing: !!playing });
  }
  function sched() { if (!timer) timer = setTimeout(report, 250); }
  ['play', 'playing', 'pause', 'ended', 'emptied', 'loadeddata'].forEach(function (t) {
    document.addEventListener(t, sched, true);
  });
  setInterval(report, 2000);
})();
"""#

enum WebPlayerHook {
    static let handlerName = "eyePlayer"
    /// User preference for opening supported web streams in NovaSurf's native player.
    static var isEnabled: Bool { BrowserSettings.playInApp }
    static var script: WKUserScript {
        WKUserScript(source: playerHookScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }
}

// MARK: - Message proxy

/// WKUserContentController keeps its handlers alive, so the handler only holds the tab weakly.
final class PlayerMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var tab: BrowserTab?

    init(_ tab: BrowserTab) {
        self.tab = tab
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        tab?.receivePlayerMessage(body, frame: message.frameInfo)
    }
}

// MARK: - Tab side

extension BrowserTab {
    func receivePlayerMessage(_ b: [String: Any], frame: WKFrameInfo) {
        switch b["kind"] as? String ?? "" {
        case "state":
            let fid = b["fid"] as? String ?? ""
            if (b["playing"] as? Bool) == true {
                playingFrames[fid] = frame
            } else {
                playingFrames[fid] = nil
            }
            let now = !playingFrames.isEmpty
            if now && !isVideoPlaying { mediaBarHidden = false }
            if now != isVideoPlaying { isVideoPlaying = now }
        case "open":
            openFromPage(b, frame: frame)
        default:
            break
        }
    }

    /// A new page: nothing is playing any more.
    func resetPlayerState() {
        playingFrames.removeAll()
        if isVideoPlaying { isVideoPlaying = false }
        playerSourceFrame = nil
        // A new document invalidates the old page's media URL and its retained AVPlayer session.
        playRequest = nil
        releasePlayerModel()
    }

    /// Bar button: open the playing video in the custom player.
    func expandPlaying() {
        guard let frame = playingFrames.values.first else { return }
        runInFrame("window.__eyeOpenPlaying&&window.__eyeOpenPlaying();", frame)
    }

    /// Download the highest quality of the video on the page (the bar / player control also lists the other qualities).
    func downloadPlaying() {
        detector.downloadBest(src: nil, duration: 0)
    }

    private func runInFrame(_ js: String, _ frame: WKFrameInfo) {
        webView.evaluateJavaScript(js, in: frame, in: .page, completionHandler: { _ in })
    }

    /// Pauses the page video, leaves any native fullscreen and reports the exact position it stopped at
    /// (nil = the frame did not answer, the position from the open message is used).
    private func takePageVideo(in frame: WKFrameInfo, done: @escaping (Double?, Bool?) -> Void) {
        webView.evaluateJavaScript("window.__eyeTaken?window.__eyeTaken():null;", in: frame, in: .page) { result in
            if case .success(let value) = result, let payload = value as? [String: Any],
               let t = (payload["time"] as? NSNumber)?.doubleValue, t >= 0 {
                done(t, payload["playing"] as? Bool)
            } else {
                done(nil, nil)
            }
        }
    }

    /// Shows the custom player without the cover slide animation, so page -> player (and back) reads as one player.
    private func presentPlayer(_ request: StreamPlayRequest, from frame: WKFrameInfo) {
        runInFrame("window.__eyeConfirm&&window.__eyeConfirm();", frame)
        playerSourceFrame = frame
        isOpeningPlayer = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { playRequest = request }
    }

    private func openFromPage(_ b: [String: Any], frame: WKFrameInfo) {
        let by = b["by"] as? String ?? "fs"
        let src = (b["src"] as? String).flatMap { URL(string: $0) }
        let frameURL = (b["page"] as? String).flatMap { URL(string: $0) } ?? webView.url
        let duration = (b["d"] as? NSNumber)?.doubleValue ?? 0
        let start = (b["t"] as? NSNumber)?.doubleValue ?? 0
        let rawTitle = (b["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pageTitle = rawTitle.isEmpty ? title : rawTitle
        let wasPlaying = b["playing"] as? Bool ?? true

        // One player at a time: a second request while the player is up or being prepared would swap the
        // cover's item and leave a detached player behind.
        guard playRequest == nil, !isOpeningPlayer else { return }

        guard let target = detector.playableTarget(src: src, duration: duration) else {
            if by == "bar" {
                DownloadManager.shared.showToast("This video can't be opened in the player")
            } else {
                // The app cannot play this one: normal page fullscreen, exactly as without the app's player.
                runInFrame("window.__eyeFallback&&window.__eyeFallback();", frame)
            }
            return
        }
        isOpeningPlayer = true
        requestContext { [weak self] ctx in
            guard let self = self, self.isOpeningPlayer else { return }
            let headers = ctx.headers(for: target, referer: frameURL)
            // Prepare the native item first while the webpage continues playing. Do not activate the audio
            // session or pause the page until AVPlayerItem is ready.
            let model = self.preparePlayerModel(url: target, headers: headers)
            model.prepareForHandoff { [weak self, weak model] ready in
                guard let self, let model, self.isOpeningPlayer else { return }
                guard ready else {
                    self.releasePlayerModel()
                    if by == "bar" {
                        DownloadManager.shared.showToast("This video could not be prepared in the player")
                    } else if by == "fs" {
                        self.runInFrame("window.__eyeFallback&&window.__eyeFallback();", frame)
                    }
                    return
                }

                // Only now pause the page and capture its final position. Retain the source frame so a tab switch
                // during this short handoff can release the held webpage video.
                self.playerSourceFrame = frame
                self.takePageVideo(in: frame) { pageTime, pageWasPlayingAtTake in
                    guard self.isOpeningPlayer else {
                        // A tab switch may happen after the JS pause but before its callback reaches native.
                        self.resumeInlineVideo(at: pageTime ?? start,
                                               playing: pageWasPlayingAtTake ?? wasPlaying, in: frame)
                        return
                    }
                    guard let pageTime else {
                        self.releasePlayerModel()
                        if by == "bar" {
                            self.runInFrame("window.__eyeConfirm&&window.__eyeConfirm();", frame)
                            DownloadManager.shared.showToast("The webpage video could not be handed off safely")
                        } else if by == "fs" {
                            self.runInFrame("window.__eyeFallback&&window.__eyeFallback();", frame)
                        }
                        return
                    }

                    let request = StreamPlayRequest(url: target, title: pageTitle, headers: headers,
                                                    startAt: pageTime,
                                                    pageWasPlaying: pageWasPlayingAtTake ?? wasPlaying,
                                                    pageSrc: src, pageDuration: duration)
                    if by == "native", #available(iOS 16.0, *) {
                        self.webView.closeAllMediaPresentations(completionHandler: {})
                    }
                    let delay: TimeInterval = by == "native" ? 0.45 : 0
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        guard self.isOpeningPlayer else { return }
                        self.presentPlayer(request, from: frame)
                    }
                }
            }
        }
    }
}

// MARK: - Which address to play

extension MediaDetector {
    private static let notNative: Set<String> = [
        "webm", "mkv", "ogv", "flv", "avi", "wmv", "mpg", "mpeg", "3gp", "3g2",
        "ogg", "oga", "opus", "wma", "mka", "amr", "mpd", "ism", "isml", "f4m", "m3u", "m4s", "ts"
    ]

    private static func canPlayNatively(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return !notNative.contains(url.pathExtension.lowercased())
    }

    /// Best video found on the page. A page that plays through blob: / MediaSource has no direct address of its own,
    /// so the detected stream (the one whose length matches the playing video, else the longest) stands in for it.
    func bestItem(src: URL?, duration: Double) -> DetectedMedia? {
        if let src = src, let hit = items.first(where: { $0.url == src && $0.state == .ready }) { return hit }
        let groups = MediaStreamGroup.groups(from: items)
        if var group = groups.first {
            if duration > 1,
               let near = groups.filter({ $0.duration > 0 })
                   .min(by: { abs($0.duration - duration) < abs($1.duration - duration) }),
               abs(near.duration - duration) < 3 {
                group = near
            }
            if let video = group.items.first(where: { !$0.isAudio && $0.state == .ready }) { return video }
        }
        return items
            .filter { $0.kind == .file && !$0.isAudio && $0.state == .ready }
            .max { ($0.sortHeight, $0.bytes) < ($1.sortHeight, $1.bytes) }
    }

    /// Address MediaPlayerView can open for the video the page is playing (nil = let the page do its own fullscreen).
    func playableTarget(src: URL?, duration: Double) -> URL? {
        if let src = src, Self.canPlayNatively(src) { return src }
        guard let item = bestItem(src: nil, duration: duration) else { return nil }
        let target = item.masterURL ?? item.url
        return Self.canPlayNatively(target) ? target : nil
    }
}

// MARK: - "Video is playing" bar

/// Slim bar above the address bar while a video plays: close, download (tap = highest quality, arrow = pick a
/// quality), open in the custom player.
struct MediaPlayingBar: View {
    @ObservedObject var tab: BrowserTab

    var body: some View {
        HStack(spacing: 16) {
            Button {
                withAnimation(Motion.standard) { tab.mediaBarHidden = true }
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel("Close")

            Image(systemName: "waveform")
                .foregroundColor(Theme.accent)
            Text("Video is playing")
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)

            Spacer(minLength: 0)

            QualityDownloadControl(detector: tab.detector, src: nil, duration: 0, tint: .primary)

            Button { tab.expandPlaying() } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .accessibilityLabel("Open in player")
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(.primary)
        .padding(.horizontal, 18)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 23, style: .continuous).fill(.ultraThinMaterial))
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}
