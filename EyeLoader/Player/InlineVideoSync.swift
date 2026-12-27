import WebKit

/// Keeps the page's own <video> and the custom player (MediaPlayerView) acting as ONE player:
/// while the custom player is open the inline video is held paused (no second audio / no detached
/// native presentation), and when the custom player closes the inline video continues at the same time.
extension BrowserTab {
    private static let holdSource = #"""
    (function(){
      function all(){return [].slice.call(document.querySelectorAll('video,audio'));}
      function hold(){
        all().forEach(function(v){
          if(!v.paused&&!v.ended){v.dataset.elHeld='1';v.pause();}
        });
      }
      var list=all();
      var marked=list.some(function(v){return v.dataset.elHeld==='1';});
      var playing=list.some(function(v){return !v.paused&&!v.ended;});
      if(!marked&&!playing){
        var best=null;
        list.forEach(function(v){
          if(!v.ended&&(v.currentTime||0)>0.5&&(!best||(v.duration||0)>(best.duration||0)))best=v;
        });
        if(best)best.dataset.elHeld='1';
      }
      hold();
      if(window.__elHold)clearInterval(window.__elHold);
      window.__elHold=setInterval(hold,350);
    })();
    """#

    /// Main frame plus every frame that played video, including the frame the custom player was opened from
    /// (its "playing" state ends as soon as the page video is paused, but it must still be held and resumed).
    private func runInPageFrames(_ js: String, including extraFrame: WKFrameInfo? = nil) {
        webView.evaluateJavaScript(js, completionHandler: nil)
        var frames = Array(playingFrames.values)
        if let source = playerSourceFrame, !frames.contains(where: { $0 === source }) {
            frames.append(source)
        }
        if let extraFrame, !frames.contains(where: { $0 === extraFrame }) {
            frames.append(extraFrame)
        }
        for frame in frames where !frame.isMainFrame {
            webView.evaluateJavaScript(js, in: frame, in: .page) { _ in }
        }
    }

    /// Custom player opened: pause the page video (and keep it paused) and close any web media presentation.
    func suspendInlineVideoForCustomPlayer() {
        runInPageFrames(Self.holdSource)
        if #available(iOS 16.0, *) {
            webView.closeAllMediaPresentations(completionHandler: {})
        }
    }

    /// Custom player closed: release the hold, jump the page video to the player's time (if it differs) and
    /// continue playing when the player was playing. `seconds` < 0 = only release the hold.
    func resumeInlineVideo(at seconds: Double, playing: Bool, in frame: WKFrameInfo? = nil) {
        let t = seconds.isFinite ? seconds : -1
        let p = playing ? "true" : "false"
        let js = #"""
        (function(t,p){
          if(window.__eyeConfirm)window.__eyeConfirm();
          if(window.__elHold){clearInterval(window.__elHold);window.__elHold=null;}
          var list=[].slice.call(document.querySelectorAll('video,audio'));
          var v=null;
          list.forEach(function(x){if(!v&&x.dataset&&x.dataset.elHeld==='1')v=x;});
          list.forEach(function(x){if(x.dataset)delete x.dataset.elHeld;});
          if(!v)return;
          try{if(isFinite(t)&&t>=0&&Math.abs((v.currentTime||0)-t)>1.5)v.currentTime=t;}catch(e){}
          if(p){var r=v.play();if(r&&r.catch)r.catch(function(){});}
        })(\#(t),\#(p));
        """#
        runInPageFrames(js, including: frame)
        playerSourceFrame = nil
        isOpeningPlayer = false
    }
}
