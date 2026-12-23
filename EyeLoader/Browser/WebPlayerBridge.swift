import SwiftUI
import UIKit
import WebKit

/// One "open this web video in the custom player" request (shown as a full-screen cover by the tab's screen).
struct StreamPlayRequest: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    let headers: [String: String]
    let startAt: Double
    /// Address / length the page's own <video> reported: tells the player's download button which video this is.
    var pageSrc: URL? = nil
    var pageDuration: Double = 0
}

// MARK: - Page script

/// Runs in every frame at document start; page fullscreen requests retain the WebKit video element.
private let playerHookScript = #"""
(function(){
if(window.__novaPlayerHook)return;window.__novaPlayerHook=true;
var fid=Math.random().toString(36).slice(2),lastSig=null,timer=null,FS='novasurf-fs',ROT='novasurf-rotated',HIDE='novasurf-hide-site-ui',video=null,isFS=false,isRotated=false,savedStyle=null,viewportMeta=null,viewportMetaCreated=false,savedViewportContent=null,root=null,originalParent=null,originalNextSibling=null;
function post(o){o.fid=fid;try{window.webkit.messageHandlers.eyePlayer.postMessage(o)}catch(_){}}
function postFS(o){try{window.webkit.messageHandlers.novasurfFS.postMessage(o)}catch(_){}}
function collectVideos(root){var a=[];if(!root||!root.querySelectorAll)return a;try{a=a.concat(Array.from(root.querySelectorAll('video')))}catch(_){};var nodes=[];try{nodes=Array.from(root.querySelectorAll('*'))}catch(_){};nodes.forEach(function(e){try{if(e.shadowRoot)a=a.concat(collectVideos(e.shadowRoot))}catch(_){}});return a}
function visible(a){return a.map(function(v){return{v:v,r:v.getBoundingClientRect()}}).filter(function(x){return x.r.width>0&&x.r.height>0}).sort(function(a,b){return b.r.width*b.r.height-a.r.width*a.r.height})}
function findActiveVideo(){var a=collectVideos(document);if(!a.length)return null;var p=visible(a.filter(function(v){return !v.paused&&!v.ended&&v.readyState>2}));if(p.length)return p[0].v;var s=visible(a);return s.length?s[0].v:a[0]}
function prepareViewportFit(){viewportMeta=document.querySelector('meta[name="viewport"]');viewportMetaCreated=false;savedViewportContent=null;if(viewportMeta){savedViewportContent=viewportMeta.getAttribute('content');var content=savedViewportContent||'';if(!/viewport-fit\s*=/.test(content)){viewportMeta.setAttribute('content',content?(content.replace(/\s*$/,'')+', viewport-fit=cover'):'viewport-fit=cover')}}else{viewportMeta=document.createElement('meta');viewportMeta.name='viewport';viewportMeta.setAttribute('content','width=device-width, initial-scale=1, viewport-fit=cover');(document.head||document.documentElement).appendChild(viewportMeta);viewportMetaCreated=true}}function restoreViewportFit(){if(!viewportMeta)return;if(viewportMetaCreated){if(viewportMeta.parentNode)viewportMeta.parentNode.removeChild(viewportMeta)}else if(savedViewportContent===null){viewportMeta.removeAttribute('content')}else{viewportMeta.setAttribute('content',savedViewportContent)}viewportMeta=null;viewportMetaCreated=false;savedViewportContent=null}
function injectStyles(){if(document.getElementById('novasurf-fs-style'))return;var s=document.createElement('style');s.id='novasurf-fs-style';s.textContent='html.'+FS+',body.'+FS+'{overflow:hidden!important;overscroll-behavior:none!important;background:#000!important}.'+HIDE+'{display:none!important}';(document.head||document.documentElement).appendChild(s)}
function hideSiteUI(v){var p=v.parentElement;for(var d=0;d<5&&p;d++,p=p.parentElement)Array.from(p.querySelectorAll('[class*="control" i],[class*="overlay" i],[class*="player-bar" i],[class*="vjs-" i]')).forEach(function(e){if(e!==v&&!e.contains(v))e.classList.add(HIDE)})}
function restoreSiteUI(){document.querySelectorAll('.'+HIDE).forEach(function(e){e.classList.remove(HIDE)})}
function restoreFrames(){document.querySelectorAll('iframe[data-novasurf-old-style]').forEach(function(f){var s=f.getAttribute('data-novasurf-old-style');if(s)f.setAttribute('style',s);else f.removeAttribute('style');f.removeAttribute('data-novasurf-old-style')})}
function expandIframeIfNeeded(){if(window===window.top)return;try{var f=window.frameElement;if(f){if(!f.hasAttribute('data-novasurf-old-style'))f.setAttribute('data-novasurf-old-style',f.getAttribute('style')||'');Object.assign(f.style,{position:'fixed',inset:'0',width:'100vw',height:'100vh',zIndex:'2147483646',background:'#000'});return}}catch(_){};try{window.parent.postMessage({type:'novasurf-expand-iframe'},'*')}catch(_){}}
window.addEventListener('message',function(e){if(e.data&&e.data.type==='novasurf-expand-iframe'){Array.from(document.querySelectorAll('iframe')).forEach(function(f){if(f.contentWindow!==e.source)return;if(!f.hasAttribute('data-novasurf-old-style'))f.setAttribute('data-novasurf-old-style',f.getAttribute('style')||'');Object.assign(f.style,{position:'fixed',inset:'0',width:'100vw',height:'100vh',zIndex:'2147483646',background:'#000'})})}else if(e.data&&e.data.type==='novasurf-restore-iframe')restoreFrames();else if(e.data&&e.data.type==='novasurf-enter-request')enter();else if(e.data&&e.data.type==='novasurf-exit-request')exit();else if(e.data&&e.data.type==='novasurf-rotate-request')toggleRotate();else if(e.data&&e.data.type==='novasurf-play-request')togglePlay();else if(e.data&&e.data.type==='novasurf-seek-request')seekTo(e.data.value);else if(e.data&&e.data.type==='novasurf-skip-request')skip(e.data.value);else if(e.data&&e.data.type==='novasurf-mute-request')toggleMute()});
function syncVideoOrientation(){if(isFS&&video&&video.videoWidth>0&&video.videoHeight>0)postFS({type:'orientation-request',landscape:video.videoWidth>video.videoHeight})}
function enter(target){var v=target||findActiveVideo();if(!v||isFS||!v.parentNode)return;injectStyles();prepareViewportFit();video=v;isFS=true;isRotated=false;savedStyle=v.getAttribute('style');originalParent=v.parentNode;originalNextSibling=v.nextSibling;var wasPlaying=!v.paused;expandIframeIfNeeded();hideSiteUI(v);v.classList.remove(ROT);root=document.createElement('div');root.id='novasurf-fs-root';var rs=root.style;rs.setProperty('position','fixed','important');rs.setProperty('top','0','important');rs.setProperty('left','0','important');rs.setProperty('right','0','important');rs.setProperty('bottom','0','important');rs.setProperty('width','100vw','important');rs.setProperty('height','100vh','important');rs.setProperty('height','100dvh','important');rs.setProperty('z-index','2147483647','important');rs.setProperty('background','#000','important');rs.setProperty('display','flex','important');rs.setProperty('align-items','center','important');rs.setProperty('justify-content','center','important');rs.setProperty('overflow','hidden','important');rs.setProperty('box-sizing','border-box','important');rs.setProperty('padding','0','important');rs.setProperty('touch-action','manipulation','important');document.documentElement.appendChild(root);root.appendChild(v);v.classList.add(FS);var vs=v.style;vs.setProperty('width','100%','important');vs.setProperty('height','100%','important');vs.setProperty('max-width','none','important');vs.setProperty('max-height','none','important');vs.setProperty('object-fit','contain','important');vs.setProperty('position','static','important');vs.setProperty('margin','0','important');vs.setProperty('padding','0','important');vs.setProperty('border','0','important');vs.setProperty('background','#000','important');vs.setProperty('transform','none','important');document.documentElement.classList.add(FS);if(document.body)document.body.classList.add(FS);if(wasPlaying&&v.paused){try{var playResult=v.play();if(playResult&&playResult.catch)playResult.catch(function(){})}catch(_){}}video.addEventListener('loadedmetadata',syncVideoOrientation);video.addEventListener('resize',syncVideoOrientation);startStateReporting();postFS({type:'fs-entered',currentTime:Number(v.currentTime)||0,duration:isFinite(v.duration)?v.duration:0,paused:v.paused,muted:v.muted,landscape:v.videoWidth>v.videoHeight})}
function exit(){if(!isFS||!video)return;stopStateReporting();var old=video;old.classList.remove(FS,ROT);if(originalParent){try{originalParent.insertBefore(old,originalNextSibling&&originalNextSibling.parentNode===originalParent?originalNextSibling:null)}catch(_){}}if(root&&root.parentNode)root.parentNode.removeChild(root);if(savedStyle!==null)old.setAttribute('style',savedStyle);else old.removeAttribute('style');document.documentElement.classList.remove(FS);if(document.body)document.body.classList.remove(FS);restoreSiteUI();restoreFrames();restoreViewportFit();try{if(window!==window.top)window.parent.postMessage({type:'novasurf-restore-iframe'},'*')}catch(_){};video=null;root=null;originalParent=null;originalNextSibling=null;isFS=false;isRotated=false;savedStyle=null;postFS({type:'fs-exited'})}
function toggleRotate(){if(!isFS||!video)return;var landscape=window.innerWidth>window.innerHeight;postFS({type:'orientation-request',landscape:!landscape})}
function videoIn(el){if(!el)return null;if(el.tagName==='VIDEO')return el;var a=collectVideos(el),p=visible(a.filter(function(v){return !v.paused&&!v.ended}));if(p.length)return p[0].v;var s=visible(a);return s.length?s[0].v:(a[0]||null)}
function wrapFullscreen(proto,name){var orig;try{orig=proto[name]}catch(_){return}if(typeof orig!=='function'||orig.__novasurfWrapped)return;var fn=function(){var v=videoIn(this);if(v){enter(v);return /requestFullscreen/i.test(name)?Promise.resolve():undefined}return orig.apply(this,arguments)};fn.__novasurfWrapped=true;try{proto[name]=fn}catch(_){}}
// Do not intercept website fullscreen APIs. Let WebKit present its native fullscreen player.
function enterFromTop(){enter();if(window===window.top)Array.from(document.querySelectorAll('iframe')).forEach(function(f){try{f.contentWindow.postMessage({type:'novasurf-enter-request'},'*')}catch(_){}})}
function exitFromTop(){exit();if(window===window.top)Array.from(document.querySelectorAll('iframe')).forEach(function(f){try{f.contentWindow.postMessage({type:'novasurf-exit-request'},'*')}catch(_){}})}
function rotateFromTop(){toggleRotate();if(window===window.top)Array.from(document.querySelectorAll('iframe')).forEach(function(f){try{f.contentWindow.postMessage({type:'novasurf-rotate-request'},'*')}catch(_){}})}
function togglePlay(){if(!video)return;try{if(video.paused){var p=video.play();if(p&&p.catch)p.catch(function(){})}else video.pause()}catch(_){}}function seekTo(sec){if(!video)return;try{var d=isFinite(video.duration)?video.duration:0;video.currentTime=Math.max(0,d>0?Math.min(d,Number(sec)||0):Number(sec)||0)}catch(_){}}function skip(delta){if(video)seekTo((Number(video.currentTime)||0)+(Number(delta)||0))}function toggleMute(){if(!video)return;video.muted=!video.muted;reportState()}var stateTimer=null;function reportState(){if(!isFS||!video)return;var d=isFinite(video.duration)?video.duration:0,buf=0;try{if(video.buffered.length)buf=video.buffered.end(video.buffered.length-1)}catch(_){}postFS({type:'state',currentTime:Number(video.currentTime)||0,duration:d,paused:!!video.paused,muted:!!video.muted,buffered:buf})}function startStateReporting(){stopStateReporting();if(!video)return;['play','pause','timeupdate','durationchange','volumechange','ended','seeked'].forEach(function(n){video.addEventListener(n,reportState)});stateTimer=setInterval(reportState,250);reportState()}function stopStateReporting(){if(stateTimer!==null){clearInterval(stateTimer);stateTimer=null}if(video){['play','pause','timeupdate','durationchange','volumechange','ended','seeked'].forEach(function(n){video.removeEventListener(n,reportState)});video.removeEventListener('loadedmetadata',syncVideoOrientation);video.removeEventListener('resize',syncVideoOrientation)}}window.addEventListener('resize',function(){if(isFS){isRotated=window.innerWidth>window.innerHeight;postFS({type:'orientation-state',landscape:isRotated})}});function broadcastCommand(type,value){if(window!==window.top)return;Array.from(document.querySelectorAll('iframe')).forEach(function(f){try{f.contentWindow.postMessage({type:type,value:value},'*')}catch(_){}})}function togglePlayFromTop(){togglePlay();broadcastCommand('novasurf-play-request')}function seekFromTop(sec){seekTo(sec);broadcastCommand('novasurf-seek-request',sec)}function skipFromTop(delta){skip(delta);broadcastCommand('novasurf-skip-request',delta)}function muteFromTop(){toggleMute();broadcastCommand('novasurf-mute-request')}window.__novasurf={enter:enterFromTop,exit:exitFromTop,toggleRotate:rotateFromTop,togglePlay:togglePlayFromTop,seekTo:seekFromTop,skip:skipFromTop,toggleMute:muteFromTop,state:function(){return{isFS:isFS,isRotated:isRotated,hasVideo:!!video}}};
function usable(v){if(v.loop)return false;var d=v.duration;if(isFinite(d)&&d>0&&d<3)return false;var r=v.getBoundingClientRect();return r.width>=120&&r.height>=70}
function report(){timer=null;var a=collectVideos(document),p=null;for(var i=0;i<a.length;i++){var v=a[i];if(!v.paused&&!v.ended&&v.readyState>2&&usable(v)){p=v;break}}var sig=p?'1':'0';if(sig===lastSig)return;lastSig=sig;post({kind:'state',playing:!!p})}
function sched(){if(!timer)timer=setTimeout(report,250)}
['play','playing','pause','ended','emptied','loadeddata'].forEach(function(x){document.addEventListener(x,sched,true)});setInterval(report,2000);
})();
"""#

enum WebPlayerHook {
    static let handlerName = "eyePlayer"
    /// Hidden switch (no Settings row yet): defaults to on.
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "eyeloader.playInApp") as? Bool ?? true
    }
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

final class CSSFullscreenMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var tab: BrowserTab?
    init(_ tab: BrowserTab) { self.tab = tab }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "novasurfFS", let body = message.body as? [String: Any] else { return }
        tab?.receiveCSSFullscreenMessage(body)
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

    /// Enter the single app-managed fullscreen path and remember the orientation to restore on exit.
    func enterCSSFullscreen() {
        if cssFullscreenEntryOrientation == nil, let scene = activeCSSFullscreenScene {
            cssFullscreenEntryOrientation = scene.interfaceOrientation.isLandscape ? .landscape : .portrait
        }
        webView.evaluateJavaScript("window.__novasurf && window.__novasurf.enter();") { _, error in
            if let error = error {
                print("[NovaSurf] CSS fullscreen entry failed: \(error)")
                DispatchQueue.main.async { DownloadManager.shared.showToast("Could not enter video fullscreen") }
            }
        }
    }
    func exitCSSFullscreen() {
        webView.evaluateJavaScript("window.__novasurf && window.__novasurf.exit();", completionHandler: nil)
    }
    /// Rotation is a real iOS interface-orientation change; the video is never CSS-rotated independently.
    func rotateCSSFullscreen() {
        let currentLandscape = activeCSSFullscreenScene?.interfaceOrientation.isLandscape ?? isCSSVideoRotated
        requestCSSFullscreenOrientation(landscape: !currentLandscape)
    }
    private var activeCSSFullscreenScene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
    }
    private func requestCSSFullscreenOrientation(landscape: Bool) {
        guard let scene = activeCSSFullscreenScene else { return }
        isCSSVideoRotated = landscape
        let mask: UIInterfaceOrientationMask = landscape ? .landscape : .portrait
        guard scene.interfaceOrientation.isLandscape != landscape else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCSSVideoRotated = scene.interfaceOrientation.isLandscape
            }
        }
    }
    private func restoreCSSFullscreenOrientation() {
        guard let entry = cssFullscreenEntryOrientation else { return }
        cssFullscreenEntryOrientation = nil
        requestCSSFullscreenOrientation(landscape: entry == .landscape)
    }
    func togglePlayCSSFullscreen() {
        runCSSFullscreenJS("window.__novasurf && window.__novasurf.togglePlay();")
    }
    func seekCSSFullscreen(to seconds: Double) {
        let value = max(0, seconds.isFinite ? seconds : 0)
        runCSSFullscreenJS("window.__novasurf && window.__novasurf.seekTo(\(value));")
    }
    func skipCSSFullscreen(_ delta: Double) {
        let value = delta.isFinite ? delta : 0
        runCSSFullscreenJS("window.__novasurf && window.__novasurf.skip(\(value));")
    }
    func toggleMuteCSSFullscreen() {
        runCSSFullscreenJS("window.__novasurf && window.__novasurf.toggleMute();")
    }
    private func runCSSFullscreenJS(_ script: String) {
        webView.evaluateJavaScript(script, completionHandler: { _, error in
            if let error = error {
                print("[NovaSurf] Fullscreen control command failed: \(error)")
            }
        })
    }
    func receiveCSSFullscreenMessage(_ body: [String: Any]) {
        DispatchQueue.main.async {
            switch body["type"] as? String ?? "" {
            case "fs-entered":
                self.isCSSVideoFullscreen = true
                self.requestCSSFullscreenOrientation(landscape: body["landscape"] as? Bool ?? false)
            case "fs-exited":
                self.isCSSVideoFullscreen = false
                self.isCSSVideoRotated = false
                self.restoreCSSFullscreenOrientation()
            case "orientation-request":
                self.requestCSSFullscreenOrientation(landscape: body["landscape"] as? Bool ?? false)
            case "orientation-state":
                self.isCSSVideoRotated = body["landscape"] as? Bool ?? false
            case "state":
                self.cssCurrentTime = (body["currentTime"] as? NSNumber)?.doubleValue ?? 0
                self.cssDuration = (body["duration"] as? NSNumber)?.doubleValue ?? 0
                self.cssPaused = body["paused"] as? Bool ?? true
                self.cssMuted = body["muted"] as? Bool ?? false
            case "fs-error": DownloadManager.shared.showToast("Could not enter video fullscreen")
            default: break
            }
        }
    }

    /// A new page: nothing is playing any more.
    func resetPlayerState() {
        playingFrames.removeAll()
        if isVideoPlaying { isVideoPlaying = false }
        if isCSSVideoFullscreen { restoreCSSFullscreenOrientation() }
        isCSSVideoFullscreen = false
        isCSSVideoRotated = false
        cssCurrentTime = 0
        cssDuration = 0
        cssPaused = true
        cssMuted = false
    }

    /// Bar Expand: keep playback in WebKit and change only presentation.
    func expandPlaying() {
        // Request native WebKit fullscreen for the active page video.
        // Playback stays in the webpage; no custom CSS fullscreen overlay is opened.
        let script = """
        (function() {
            var videos = Array.from(document.querySelectorAll('video'));
            var active = videos.find(function(v) { return !v.paused && !v.ended; }) ||
                         videos.find(function(v) { return v.readyState > 2; });
            if (!active) return;
            if (typeof active.webkitEnterFullscreen === 'function') {
                try { active.webkitEnterFullscreen(); } catch (_) {}
            } else if (typeof active.requestFullscreen === 'function') {
                try { active.requestFullscreen(); } catch (_) {}
            }
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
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
    private func takePageVideo(in frame: WKFrameInfo, done: @escaping (Double?) -> Void) {
        webView.evaluateJavaScript("window.__eyeTaken?window.__eyeTaken():-1;", in: frame, in: .page) { result in
            if case .success(let value) = result, let t = (value as? NSNumber)?.doubleValue, t >= 0 {
                done(t)
            } else {
                done(nil)
            }
        }
    }

    /// Shows the custom player without the cover slide animation, so page -> player (and back) reads as one player.
    private func presentPlayer(_ request: StreamPlayRequest, from frame: WKFrameInfo) {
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
            guard let self = self else { return }
            let headers = ctx.headers(for: target, referer: frameURL)
            // Pauses the page video and leaves any native fullscreen; its exact position becomes the start time.
            self.takePageVideo(in: frame) { pageTime in
                let request = StreamPlayRequest(url: target, title: pageTitle, headers: headers,
                                                startAt: pageTime ?? start,
                                                pageSrc: src, pageDuration: duration)
                if by == "native", #available(iOS 16.0, *) {
                    // The native control button already started WebKit's own fullscreen: close it for good.
                    self.webView.closeAllMediaPresentations(completionHandler: {})
                }
                let delay: TimeInterval = by == "native" ? 0.45 : 0
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    self.presentPlayer(request, from: frame)
                }
            }
        }
    }
}

// MARK: - Which address to play

extension MediaDetector {
    private static let notNative: Set<String> = ["webm", "mkv", "ogv", "flv", "avi", "wmv"]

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
