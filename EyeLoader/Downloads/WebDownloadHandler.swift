import WebKit

/// Bridges WKDownload (downloads that WebKit itself converts from a navigation) into the download list.
///
/// Why: APK sites (Rexdl, LiteAPK ...) use one-time / expiring / cookie-bound links. Re-requesting such a link
/// from our own URLSession fails or burns the link. With `.download` WebKit continues the very same request and
/// response, with the page's cookies, referer and POST body, so it works like Safari.
/// Trade-off: these downloads are not multi-part and cannot be paused (only cancelled and retried).
final class WebDownloadHandler: NSObject, WKDownloadDelegate {
    private final class Entry {
        let id: UUID
        let download: WKDownload
        /// Strong reference: the download must outlive a closed popup tab.
        var webView: WKWebView?
        var temp: URL?
        var expected: Int64 = -1
        var encoded = false
        var observation: NSKeyValueObservation?

        init(id: UUID, download: WKDownload) {
            self.id = id
            self.download = download
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]

    /// Call on the main thread from the web view's `didBecome download` callbacks.
    func adopt(_ download: WKDownload, pageURL: URL?) {
        let url = download.originalRequest?.url ?? pageURL
        let id = DownloadManager.shared.webBegin(url: url)
        let entry = Entry(id: id, download: download)
        entry.webView = download.webView
        entries[ObjectIdentifier(download)] = entry
        download.delegate = self
    }

    /// Cancels the WebKit download that belongs to a list item (remove / pause-as-cancel).
    func cancel(_ id: UUID) {
        guard let found = entries.first(where: { $0.value.id == id }) else { return }
        entries[found.key] = nil
        found.value.observation = nil
        found.value.download.cancel(nil)
        if let temp = found.value.temp {
            try? FileManager.default.removeItem(at: temp.deletingLastPathComponent())
        }
    }

    // MARK: WKDownloadDelegate

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        guard let entry = entries[ObjectIdentifier(download)] else {
            completionHandler(nil)
            return
        }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EyeLoaderWeb", isDirectory: true)
            .appendingPathComponent(entry.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = DownloadManager.sanitize(suggestedFilename)
        let destination = dir.appendingPathComponent(name)
        entry.temp = destination

        let http = response as? HTTPURLResponse
        let encoding = (http?.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
        entry.encoded = !(encoding.isEmpty || encoding == "identity")
        entry.expected = response.expectedContentLength > 0 ? response.expectedContentLength : -1

        let id = entry.id
        DownloadManager.shared.webNamed(id, name: name, mime: response.mimeType, total: entry.expected)
        entry.observation = download.progress.observe(\.completedUnitCount) { progress, _ in
            let bytes = progress.completedUnitCount
            DispatchQueue.main.async { DownloadManager.shared.webProgress(id, bytes: bytes) }
        }
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(download)) else { return }
        entry.observation = nil
        // With Content-Encoding the on-disk size can differ from Content-Length: skip the size check then.
        DownloadManager.shared.webFinished(entry.id, file: entry.temp, expected: entry.encoded ? -1 : entry.expected)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(download)) else { return }
        entry.observation = nil
        if let temp = entry.temp {
            try? FileManager.default.removeItem(at: temp.deletingLastPathComponent())
        }
        let ns = error as NSError
        let cancelled = ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled
        DownloadManager.shared.webFailed(entry.id, message: cancelled ? "Cancelled. Tap retry to download again." : ns.localizedDescription)
    }
}
