import SwiftUI
import UIKit
import WebKit

/// Page tools: save the current page as a PDF (whole page) or as a PNG screenshot (visible area).
/// The result is written to a temp folder and handed to `DownloadManager` through its WebKit-row API
/// (`webBegin` / `webNamed` / `webFinished`), so the file lands in Documents/Downloads, shows up in the
/// Downloads list and in the Files app, and size-checked like any other download.
enum PageTools {
    static func savePDF(tab: BrowserTab) {
        guard let web = tab.webView as WKWebView? else { return }
        let name = fileName(for: tab, ext: "pdf")
        let source = tab.url
        DownloadManager.shared.showToast("Creating PDF...")
        // Default configuration: the whole scrollable page as one continuous PDF page.
        web.createPDF(configuration: WKPDFConfiguration()) { result in
            switch result {
            case .success(let data):
                deliver(data: data, name: name, mime: "application/pdf", source: source)
            case .failure(let error):
                DownloadManager.shared.showToast("PDF failed: \(error.localizedDescription)")
            }
        }
    }

    static func saveScreenshot(tab: BrowserTab) {
        guard let web = tab.webView as WKWebView? else { return }
        let name = fileName(for: tab, ext: "png")
        let source = tab.url
        let config = WKSnapshotConfiguration()
        // Pixel-sharp: width in pixels = view width in points x screen scale.
        config.snapshotWidth = NSNumber(value: Double(web.bounds.width * UIScreen.main.scale))
        config.afterScreenUpdates = true
        web.takeSnapshot(with: config) { image, error in
            guard let image = image, let data = image.pngData() else {
                let text = error?.localizedDescription ?? "no image"
                DownloadManager.shared.showToast("Screenshot failed: \(text)")
                return
            }
            deliver(data: data, name: name, mime: "image/png", source: source)
        }
    }

    // MARK: Helpers

    private static func fileName(for tab: BrowserTab, ext: String) -> String {
        var base = tab.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { base = tab.url?.host ?? "page" }
        if base.count > 60 { base = String(base.prefix(60)) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        return DownloadManager.sanitize("\(base) \(stamp)") + "." + ext
    }

    /// Writes the data into its own temp folder (`webFinished` removes that folder afterwards) and registers it.
    private static func deliver(data: Data, name: String, mime: String, source: URL?) {
        guard !data.isEmpty else {
            DownloadManager.shared.showToast("Nothing to save: the page is empty")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let file = dir.appendingPathComponent(name)
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
            } catch {
                try? fm.removeItem(at: dir)
                DispatchQueue.main.async {
                    DownloadManager.shared.showToast("Could not save: \(error.localizedDescription)")
                }
                return
            }
            let size = Int64(data.count)
            DispatchQueue.main.async {
                let manager = DownloadManager.shared
                let id = manager.webBegin(url: source)
                manager.webNamed(id, name: name, mime: mime, total: size)
                manager.webFinished(id, file: file, expected: size)
            }
        }
    }
}
