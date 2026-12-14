import SwiftUI
import WebKit

/// Long-press menu for links and images: Open in New Tab, Download Link, Copy Link, Download Image, followed by
/// the system's own actions (Open, Share, Save to Photos ...). Link addresses come from WebKit; the image address
/// comes from a tiny script that remembers the <img> under the last finger-down (main frame only).
enum LinkMenuHook {
    /// Evaluated when the menu is about to show: `{ img: "https://..." | null }` for the last touch.
    static let readSource = "window.__elLast||null"

    static let script = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)

    private static let source = #"""
    (function(){
      if (window.__elLastHook) return;
      window.__elLastHook = 1;
      function pick(e) {
        var found = null;
        try {
          var t = e.target;
          var img = (t && t.tagName === 'IMG') ? t : ((t && t.closest) ? t.closest('img') : null);
          if (img) {
            var src = img.currentSrc || img.src || '';
            if (/^https?:/i.test(src)) found = src;
          }
        } catch (err) {}
        window.__elLast = { img: found };
      }
      window.addEventListener('touchstart', pick, { capture: true, passive: true });
    })();
    """#
}

extension BrowserTab {
    /// http(s) addresses only (mailto:, javascript:, blob: ... get no EyeLoader actions).
    fileprivate static func webURL(_ url: URL?) -> URL? {
        guard let url = url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    func webView(_ webView: WKWebView,
                 contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                 completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        let link = Self.webURL(elementInfo.linkURL)
        webView.evaluateJavaScript(LinkMenuHook.readSource) { [weak self] result, _ in
            guard let self = self else {
                completionHandler(nil)
                return
            }
            let imageText = (result as? [String: Any])?["img"] as? String
            let image = Self.webURL(imageText.flatMap { URL(string: $0) })
            // Nothing we can add: let WebKit show its normal menu.
            guard link != nil || image != nil else {
                completionHandler(nil)
                return
            }
            completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { suggested in
                // WebKit's own "Copy Link" / "Add to Reading List" are replaced by ours / not useful here.
                let system = suggested.filter { !["Copy Link", "Add to Reading List"].contains($0.title) }
                return UIMenu(children: self.linkMenuActions(link: link, image: image) + system)
            })
        }
    }

    fileprivate func linkMenuActions(link: URL?, image: URL?) -> [UIMenuElement] {
        var items: [UIMenuElement] = []
        if let link = link {
            items.append(UIAction(title: "Open in New Tab", image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in
                self?.onOpenInNewTab?(URLRequest(url: link))
            })
            items.append(UIAction(title: "Download Link", image: UIImage(systemName: "arrow.down.circle")) { [weak self] _ in
                self?.downloadFile(from: link, isImage: false)
            })
            items.append(UIAction(title: "Copy Link", image: UIImage(systemName: "link")) { _ in
                UIPasteboard.general.string = link.absoluteString
            })
        }
        if let image = image {
            items.append(UIAction(title: "Download Image", image: UIImage(systemName: "photo.badge.arrow.down")) { [weak self] _ in
                self?.downloadFile(from: image, isImage: true)
            })
        }
        return items
    }

    /// Hands an address to EyeLoader's own download engine with this tab's referer, user agent and cookies.
    func downloadFile(from url: URL, isImage: Bool) {
        requestContext { context in
            var name = url.lastPathComponent
            if name.isEmpty || name == "/" { name = url.host ?? "download" }
            var ext = (name as NSString).pathExtension
            let base = DownloadManager.sanitize((name as NSString).deletingPathExtension)
            if ext.isEmpty && isImage { ext = "jpg" }
            let fileName = ext.isEmpty ? base : base + "." + ext
            DownloadManager.shared.enqueue(url: url,
                                           suggestedName: fileName,
                                           referer: context.referer,
                                           userAgent: context.userAgent,
                                           cookies: context.cookies)
        }
    }
}
