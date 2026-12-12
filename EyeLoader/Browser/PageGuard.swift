import Foundation
import WebKit

/// Pop-up / unwanted-redirect guard and ad / cookie-banner cleanup (Settings > Privacy & Data).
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

    private static func json(_ list: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: list),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    // MARK: Scripts

    /// Every frame: window.open only after a real tap, one per tap, and a tap on a non-link area may not open
    /// another site (the classic "tap anywhere = ad tab" layer).
    static let popupScript = WKUserScript(source: popupSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)

    /// Main frame: hides common ad slots and cookie / consent banners with CSS and frees a page scroll lock left
    /// behind by a hidden banner. No clicks, no cookie changes.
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
      function interactive(t) {
        try { return !!(t && t.closest && t.closest(INTERACTIVE)); } catch (e) { return false; }
      }
      function begin(e) { gesture = { t: Date.now(), ok: interactive(e.target), n: 0 }; }
      window.addEventListener('pointerdown', begin, true);
      window.addEventListener('touchstart', begin, true);
      window.open = function (url) {
        try {
          var now = Date.now();
          var g = (gesture && now - gesture.t < 1500) ? gesture : null;
          if (!g) {
            if (navigator.userActivation && navigator.userActivation.isActive) { g = gesture = { t: now, ok: false, n: 0 }; }
            else { return null; }
          }
          if (g.n >= 1) { return null; }
          if (!g.ok) {
            var u = null;
            if (url) { try { u = new URL(String(url), location.href); } catch (e) {} }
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
        'ins.adsbygoogle', '[id^="google_ads_iframe"]', '[id^="google_ads_frame"]', '[id^="div-gpt-ad"]',
        'iframe[id^="aswift_"]', '[data-google-query-id]', 'amp-ad', 'amp-embed',
        'iframe[src*="doubleclick.net"]', 'iframe[src*="googlesyndication.com"]',
        'iframe[src*="popads"]', 'iframe[src*="propellerads"]', 'iframe[src*="exoclick"]',
        'iframe[src*="juicyads"]', 'iframe[src*="adsterra"]', 'iframe[src*="taboola.com"]', 'iframe[src*="outbrain.com"]'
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
    })();
    """#
}
