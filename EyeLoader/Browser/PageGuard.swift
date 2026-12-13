import Foundation
import WebKit

/// Pop-up / unwanted-redirect guard and ad / cookie-banner / overlay cleanup (Settings > Ad Blocking).
/// Nothing here touches cookies, storage, forms or consent buttons, so logins and sessions are not affected.
enum PageGuard {
    // MARK: Shared lists (Swift and the injected JavaScript read the same data)

    private static let secondLevelLabels = ["co", "com", "net", "org", "gov", "edu", "ac"]

    /// Sign-in, payment, share and messaging sites: pop-ups / redirects to them are never blocked.
    private static let trustedSites = [
        "google.com", "googleapis.com", "gstatic.com", "apple.com", "icloud.com", "microsoft.com",
        "microsoftonline.com", "live.com", "office.com", "facebook.com", "fb.com", "instagram.com",
        "twitter.com", "x.com", "github.com", "gitlab.com", "paypal.com", "stripe.com", "discord.com",
        "telegram.org", "t.me", "whatsapp.com", "linkedin.com", "reddit.com", "cloudflare.com",
        "amazon.com", "bkash.com", "nagad.com.bd", "sslcommerz.com", "shurjopay.com.bd"
    ]

    /// Address paths that look like sign-in / payment / share flows: never blocked either.
    private static let trustedPathWords = [
        "oauth", "authorize", "/auth", "login", "log-in", "signin", "sign-in", "sso",
        "checkout", "payment", "/pay", "share", "intent/", "dialog/"
    ]

    /// Files a download site may open in a new tab on its own (kept out of the "script popped a tab" rule).
    private static let fileExtensions = [
        "apk", "xapk", "zip", "rar", "7z", "exe", "msi", "dmg", "ipa", "iso", "pdf",
        "mp4", "mkv", "mp3", "m4a", "avi", "mov", "webm", "m3u8", "torrent"
    ]

    /// Rough registrable domain (example.co.uk, sub.example.com.bd -> example.com.bd).
    static func site(_ host: String) -> String {
        let parts = host.lowercased().split(separator: ".").map(String.init)
        guard parts.count > 2 else { return parts.joined(separator: ".") }
        let n = parts.count
        if parts[n - 1].count == 2 && secondLevelLabels.contains(parts[n - 2]) {
            return parts.suffix(3).joined(separator: ".")
        }
        return parts.suffix(2).joined(separator: ".")
    }

    static func isTrusted(_ url: URL) -> Bool {
        if let host = url.host, trustedSites.contains(site(host)) { return true }
        let path = url.path.lowercased()
        return trustedPathWords.contains { path.contains($0) }
    }

    /// Address ends in a downloadable file type (apk, zip, mp4 ...).
    static func looksLikeFile(_ url: URL) -> Bool {
        fileExtensions.contains(url.pathExtension.lowercased())
    }

    private static func json(_ list: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: list),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    // MARK: Scripts

    /// Every frame: window.open only after a real tap, one per tap, a tap on a non-link area may not open
    /// another site (the classic "tap anywhere = ad tab" layer), script-made clicks on such links are dropped,
    /// and pop-up / push-ad networks can never be opened.
    static let popupScript = WKUserScript(source: popupSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)

    /// Main frame: hides common ad slots and cookie / consent banners with CSS, removes invisible full-screen
    /// click-catcher layers and frees a page scroll lock left behind by a hidden banner. No clicks, no cookie changes.
    static let cleanScript = WKUserScript(source: cleanSource, injectionTime: .atDocumentStart, forMainFrameOnly: true)

    private static let popupSource = #"""
    (function(){
      if (window.__elGuard) return;
      try { Object.defineProperty(window, '__elGuard', { value: 1 }); } catch (e) { window.__elGuard = 1; }
      var nativeOpen = window.open;
      if (typeof nativeOpen !== 'function') return;
      var SLD = \#(json(secondLevelLabels));
      var TRUST_SITES = \#(json(trustedSites));
      var TRUST_WORDS = \#(json(trustedPathWords));
      var REDIR = \#(json(AdBlocker.redirectNetworks));
      var FILES = \#(json(fileExtensions));
      var INTERACTIVE = 'a[href],button,input,select,textarea,label,summary,[role="button"],[role="link"],[role="menuitem"],[role="tab"]';
      var gesture = null;
      function site(h) {
        var p = String(h || '').toLowerCase().split('.');
        var n = p.length;
        if (n <= 2) return p.join('.');
        if (p[n - 1].length === 2 && SLD.indexOf(p[n - 2]) >= 0) return p.slice(n - 3).join('.');
        return p.slice(n - 2).join('.');
      }
      function trusted(u) {
        if (TRUST_SITES.indexOf(site(u.hostname)) >= 0) return true;
        var path = u.pathname.toLowerCase();
        for (var i = 0; i < TRUST_WORDS.length; i++) { if (path.indexOf(TRUST_WORDS[i]) >= 0) return true; }
        return false;
      }
      function fileLike(u) {
        var m = u.pathname.toLowerCase().match(/\.([a-z0-9]+)$/);
        return !!m && FILES.indexOf(m[1]) >= 0;
      }
      function interactive(t) {
        try { return !!(t && t.closest && t.closest(INTERACTIVE)); } catch (e) { return false; }
      }
      function begin(e) { gesture = { t: Date.now(), ok: interactive(e.target), n: 0 }; }
      window.addEventListener('pointerdown', begin, true);
      window.addEventListener('touchstart', begin, true);
      window.addEventListener('click', function (e) {
        try {
          if (e.isTrusted) return;
          if (!gesture || Date.now() - gesture.t > 1500 || gesture.ok) return;
          var a = e.target && e.target.closest ? e.target.closest('a[href]') : null;
          if (!a || a.hasAttribute('download')) return;
          if (String(a.getAttribute('target') || '').toLowerCase() !== '_blank') return;
          var u = new URL(a.href, location.href);
          if (u.protocol !== 'http:' && u.protocol !== 'https:') return;
          var s = site(u.hostname);
          if (REDIR.indexOf(s) >= 0 || (s !== site(location.hostname) && !trusted(u) && !fileLike(u))) {
            e.preventDefault();
            e.stopImmediatePropagation();
          }
        } catch (err) {}
      }, true);
      window.open = function (url) {
        try {
          var u = null;
          if (url) { try { u = new URL(String(url), location.href); } catch (e) {} }
          if (u && REDIR.indexOf(site(u.hostname)) >= 0) { return null; }
          var now = Date.now();
          var g = (gesture && now - gesture.t < 1500) ? gesture : null;
          if (!g) {
            if (navigator.userActivation && navigator.userActivation.isActive) { g = gesture = { t: now, ok: false, n: 0 }; }
            else { return null; }
          }
          if (g.n >= 1) { return null; }
          if (!g.ok) {
            if (!u || u.protocol === 'about:') { return null; }
            if (site(u.hostname) !== site(location.hostname) && !trusted(u)) { return null; }
          }
          g.n++;
        } catch (e) {}
        return nativeOpen.apply(window, arguments);
      };
    })();
    """#

    private static let cleanSource = #"""
    (function(){
      if (window.__elClean) return;
      window.__elClean = 1;
      var SLD = \#(json(secondLevelLabels));
      var BANNERS = [
        '#onetrust-consent-sdk', '#onetrust-banner-sdk', '.onetrust-pc-dark-filter',
        '#CybotCookiebotDialog', '#CybotCookiebotDialogBodyUnderlay',
        '#didomi-host', '.qc-cmp2-container', '#qc-cmp2-container',
        '#truste-consent-track', '#consent_blackbar', '.truste_overlay',
        '.cc-window', '.cc-banner', '#cookie-law-info-bar', '#cookie-law-info-again', '.cli-modal-backdrop',
        '.cmplz-cookiebanner', '#cmplz-cookiebanner-container', '#usercentrics-root',
        'div[id^="sp_message_container_"]', '#iubenda-cs-banner', '.iubenda-cs-overlay',
        '.osano-cm-window', '.osano-cm-dialog', '.klaro', '#cookiescript_injected', '#cookiescript_injected_wrapper',
        '.fc-consent-root', '#moove_gdpr_cookie_info_bar', '#catapult-cookie-bar', '.evidon-banner',
        '#hs-eu-cookie-confirmation', '#tarteaucitronRoot', '#tarteaucitronAlertBig', '#axeptio_overlay',
        '#sd-cmp', '#cookie-notice', '#cookie-banner', '#cookie-consent', '#cookieNotice', '.js-cookie-consent'
      ];
      ['cookie-banner', 'cookie-consent', 'cookie-notice', 'cookiebanner', 'cookie-bar', 'cookie-popup',
       'consent-banner', 'gdpr-banner', 'gdpr-consent', 'cookie-law'].forEach(function (w) {
        BANNERS.push('[id*="' + w + '" i]:not(html):not(body)');
        BANNERS.push('[class*="' + w + '" i]:not(html):not(body)');
      });
      var ADS = [
        'ins.adsbygoogle', 'ins[data-ad-status]', '.adsbygoogle', '.google-auto-placed',
        '[id^="google_ads_iframe"]', '[id^="google_ads_frame"]', '[id^="div-gpt-ad"]',
        'iframe[id^="aswift_"]', '[data-google-query-id]', 'amp-ad', 'amp-embed',
        '[data-ad-slot]', '[data-ad-client]', '[data-ad-unit]', '[data-adunit]',
        '.advertisement', '.adsbox', 'div[aria-label="Advertisement" i]', '[id*="adhesion" i]',
        '[id^="taboola-"]', '[id^="outbrain"]', '.OUTBRAIN', '.trc_rbox_container',
        'iframe[src*="doubleclick.net"]', 'iframe[src*="googlesyndication.com"]',
        'iframe[src*="popads"]', 'iframe[src*="propellerads"]', 'iframe[src*="exoclick"]',
        'iframe[src*="juicyads"]', 'iframe[src*="adsterra"]', 'iframe[src*="taboola.com"]', 'iframe[src*="outbrain.com"]',
        'iframe[src*="realsrv"]', 'iframe[src*="magsrv"]', 'iframe[src*="amazon-adsystem"]',
        'iframe[src*="adnxs"]', 'iframe[src*="pubmatic"]', 'iframe[src*="criteo"]', 'iframe[src*="mgid"]'
      ];
      function valid(sel) {
        try { document.createDocumentFragment().querySelector(sel); return true; } catch (e) { return false; }
      }
      var banners = BANNERS.filter(valid);
      var ads = ADS.filter(valid);
      var css = banners.concat(ads).join(',') + '{display:none!important}';
      function addStyle(text) {
        var root = document.head || document.documentElement;
        if (!root) return false;
        var s = document.createElement('style');
        s.textContent = text;
        root.appendChild(s);
        return true;
      }
      if (!addStyle(css)) {
        var wait = setInterval(function () { if (addStyle(css)) clearInterval(wait); }, 20);
        setTimeout(function () { clearInterval(wait); }, 5000);
      }
      var unlocked = false;
      function bannerPresent() {
        for (var i = 0; i < banners.length; i++) { if (document.querySelector(banners[i])) return true; }
        return false;
      }
      function unlock() {
        var html = document.documentElement, body = document.body;
        if (!html || !body) return;
        var hs = getComputedStyle(html), bs = getComputedStyle(body);
        var locked = hs.overflow === 'hidden' || bs.overflow === 'hidden' || bs.position === 'fixed';
        if (!locked) return;
        var rule = 'html,body{overflow:auto!important}';
        if (bs.position === 'fixed') rule += 'body{position:static!important}';
        addStyle(rule);
        unlocked = true;
      }
      var tries = 0;
      var timer = setInterval(function () {
        tries++;
        try { if (bannerPresent()) unlock(); } catch (e) {}
        if (unlocked || tries >= 30) clearInterval(timer);
      }, 400);

      // Invisible full-screen click-catcher layers ("tap anywhere = ad"): empty, see-through, fixed / absolute,
      // covering the screen. Layers with text, forms, media or a video behind them are left alone.
      function site(h) {
        var p = String(h || '').toLowerCase().split('.');
        var n = p.length;
        if (n <= 2) return p.join('.');
        if (p[n - 1].length === 2 && SLD.indexOf(p[n - 2]) >= 0) return p.slice(n - 3).join('.');
        return p.slice(n - 2).join('.');
      }
      var AD_HINT = /(^|[^a-z])(ads?|advert|adserver|banner|sponsor|doubleclick|googlesyndication|exoclick|adsterra|propeller|popads|popcash|taboola|outbrain|realsrv|magsrv|juicyads|clickadu|hilltop|monetag)([^a-z]|$)/i;
      function covers(r) { return r.width >= innerWidth * 0.85 && r.height >= innerHeight * 0.85; }
      function overVideo(r) {
        var v = document.getElementsByTagName('video');
        for (var i = 0; i < v.length; i++) {
          var b = v[i].getBoundingClientRect();
          if (b.width > 0 && b.height > 0 && b.right > r.left && b.left < r.right && b.bottom > r.top && b.top < r.bottom) return true;
        }
        return false;
      }
      function emptyOverlay(el) {
        if ((el.textContent || '').trim().length > 0) return false;
        if (el.querySelector('video,audio,canvas,input,textarea,select,button,svg,img,picture,form')) return false;
        var fr = el.querySelectorAll('iframe');
        for (var i = 0; i < fr.length; i++) { if (!AD_HINT.test(fr[i].src || '')) return false; }
        return true;
      }
      function seeThrough(cs) {
        if (cs.backgroundImage && cs.backgroundImage !== 'none') return false;
        if (parseFloat(cs.opacity) < 0.05) return true;
        var bg = cs.backgroundColor, a = 1;
        var m = bg.match(/rgba?\(([^)]+)\)/);
        if (m) { var p = m[1].split(','); a = p.length > 3 ? parseFloat(p[3]) : 1; }
        else if (bg === 'transparent') { a = 0; }
        return a < 0.05;
      }
      function crossSite(href) {
        try { return site(new URL(href, location.href).hostname) !== site(location.hostname); } catch (e) { return false; }
      }
      function judge(el, cs, r) {
        if (el.tagName === 'IFRAME') return AD_HINT.test(el.src || '');
        if (!emptyOverlay(el) || !seeThrough(cs)) return false;
        if (el.closest && el.closest('[class*="player" i],[class*="video" i],[id*="player" i],[id*="video" i]')) return false;
        if (overVideo(r)) return el.tagName === 'A' && crossSite(el.href);
        return true;
      }
      function hide(el) {
        el.style.setProperty('display', 'none', 'important');
        try { unlock(); } catch (e) {}
      }
      function sweep() {
        try {
          var w = innerWidth, h = innerHeight;
          if (!w || !h) return;
          var pts = [[w / 2, h / 2], [w / 2, h * 0.25], [w / 2, h * 0.75], [w * 0.2, h / 2], [w * 0.8, h / 2]];
          pts.forEach(function (p) {
            var stack = document.elementsFromPoint(p[0], p[1]);
            for (var s = 0; s < Math.min(stack.length, 3); s++) {
              var el = stack[s];
              for (var up = 0; up < 4 && el && el !== document.body && el !== document.documentElement; up++, el = el.parentElement) {
                var cs = getComputedStyle(el);
                if (cs.position !== 'fixed' && cs.position !== 'absolute') continue;
                var r = el.getBoundingClientRect();
                if (!covers(r)) continue;
                if (judge(el, cs, r)) hide(el);
                break;
              }
            }
          });
        } catch (e) {}
      }
      var lastRun = 0, pending = null;
      function schedule() {
        if (pending) return;
        var wait = Math.max(350, 1000 - (Date.now() - lastRun));
        pending = setTimeout(function () { pending = null; lastRun = Date.now(); sweep(); }, wait);
      }
      function startSweeps() {
        schedule();
        try {
          new MutationObserver(schedule).observe(document.documentElement,
            { childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'class'] });
        } catch (e) {}
        window.addEventListener('load', schedule);
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', startSweeps);
      else startSweeps();
    })();
    """#
}
