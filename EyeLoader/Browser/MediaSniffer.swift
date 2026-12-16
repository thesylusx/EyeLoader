import WebKit

/// Extra stream detection for playlists the main detector cannot recognise by file name: fetch / XHR answers are
/// identified by their Content-Type (extension-less HLS / DASH) and by the final address after redirects.
/// Reports through the same `eyeMedia` handler, so `MediaDetector` de-duplicates and lists them as usual.
enum MediaSniffer {
    static var script: WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }

    private static let source = #"""
    (function () {
      if (window.__eyeSniffHook) return;
      window.__eyeSniffHook = true;
      var seen = {};
      function kindOf(type, url) {
        type = (type || '').toLowerCase();
        if (type.indexOf('mpegurl') >= 0) return 'hls';
        if (type.indexOf('dash+xml') >= 0) return 'dash';
        var p = '';
        try { p = new URL(url).pathname.toLowerCase(); } catch (e) {}
        if (/\.m3u8$/.test(p)) return 'hls';
        if (/\.mpd$/.test(p)) return 'dash';
        return null;
      }
      function sniff(url, type) {
        try {
          if (!url || url.indexOf('http') !== 0 || seen[url]) return;
          var kind = kindOf(type, url);
          if (!kind) return;
          seen[url] = 1;
          window.webkit.messageHandlers.\#(MediaDetector.handlerName).postMessage({ url: url, kind: kind, page: location.href });
        } catch (e) {}
      }
      var origFetch = window.fetch;
      if (origFetch) {
        window.fetch = function () {
          var result = origFetch.apply(this, arguments);
          try {
            result.then(function (r) {
              try { sniff(r.url, r.headers.get('content-type')); } catch (e) {}
            }, function () {});
          } catch (e) {}
          return result;
        };
      }
      var origSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.send = function () {
        var x = this;
        try {
          x.addEventListener('readystatechange', function () {
            if (x.readyState === 2) sniff(x.responseURL, x.getResponseHeader('content-type'));
          });
        } catch (e) {}
        return origSend.apply(this, arguments);
      };
    })();
    """#
}
