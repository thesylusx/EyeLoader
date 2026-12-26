import WebKit

/// Bridges WKDownload (downloads that WebKit itself converts from a navigation) into the download list.
///
/// Why: APK sites (Rexdl, LiteAPK ...) use one-time / expiring / cookie-bound links. Re-requesting such a link
/// from our own URLSession fails or burns the link. With `.download` WebKit continues the very same request and
/// response, with the page's cookies, referer and POST body, so it works like Safari.
/// Trade-off: these downloads are single-stream. WebKit resume data is used for pause and recoverable failures
/// while the originating WKWebView remains alive; it cannot be restored after process relaunch.
///
/// Zero-byte junk (empty responses, downloads that end without data) is removed instead of being listed.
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
        var isCancellingForPause = false
        var isResuming = false
        var previousTempDirectories: [URL] = []

        init(id: UUID, download: WKDownload) {
            self.id = id
            self.download = download
        }
    }

    private final class ResumeRecord {
        let fileURL: URL
        let webView: WKWebView
        let expected: Int64
        let encoded: Bool
        let tempDirectories: [URL]
        let createdAt = Date()

        init(fileURL: URL, webView: WKWebView, expected: Int64, encoded: Bool,
             tempDirectories: [URL]) {
            self.fileURL = fileURL
            self.webView = webView
            self.expected = expected
            self.encoded = encoded
            self.tempDirectories = tempDirectories
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    // WKDownload resume data is process/session-bound in practice: retain the originating WKWebView in memory.
    // The data itself is stored outside items.json; stale records are discarded on the next launch.
    private var resumable: [UUID: ResumeRecord] = [:]
    private var pendingResumes = Set<UUID>()
    /// Bounds both a resume request that never returns a WKDownload and one that starts but never transfers bytes.
    private var resumeWatchdogs: [UUID: DispatchWorkItem] = [:]
    private let resumeStartTimeout: TimeInterval = 45
    private let maxRetainedWebViews = 3

    private static var resumeDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("EyeLoaderWebResume", isDirectory: true)
    }

    override init() {
        super.init()
        let fm = FileManager.default
        // A restored process has no original WKWebView, so old WebKit resume data is not actionable.
        try? fm.removeItem(at: Self.resumeDirectory)
        try? fm.createDirectory(at: Self.resumeDirectory, withIntermediateDirectories: true)
        // Any in-progress WebKit destination belongs to a dead process-local WKDownload.
        // Remove the dedicated temp root so interrupted page downloads cannot leave orphan files.
        let staleWebDownloads = fm.temporaryDirectory.appendingPathComponent("EyeLoaderWeb", isDirectory: true)
        try? fm.removeItem(at: staleWebDownloads)
    }

    func canResume(_ id: UUID) -> Bool {
        guard let record = resumable[id] else { return false }
        return FileManager.default.fileExists(atPath: record.fileURL.path)
    }

    /// Call on the main thread from the web view's `didBecome download` callbacks.
    func adopt(_ download: WKDownload, pageURL: URL?) {
        let url = download.originalRequest?.url ?? pageURL
        let id = DownloadManager.shared.webBegin(url: url)
        let entry = Entry(id: id, download: download)
        entry.webView = download.webView
        entries[ObjectIdentifier(download)] = entry
        download.delegate = self
    }

    /// Pause a page download and ask WebKit for resumable state. Some responses are not resumable.
    func pause(_ id: UUID) {
        guard let found = entries.first(where: { $0.value.id == id }) else {
            DownloadManager.shared.webResumeUnavailable(id)
            return
        }
        let key = found.key
        let entry = found.value
        guard !entry.isCancellingForPause else { return }
        cancelResumeWatchdog(id)
        entry.isCancellingForPause = true
        entry.download.cancel { [weak self, weak entry] data in
            DispatchQueue.main.async {
                guard let self = self, let entry = entry, self.entries[key] === entry else { return }
                self.entries[key] = nil
                entry.observation = nil
                if let data = data, !data.isEmpty, let webView = entry.webView {
                    self.storeResumeData(data, for: entry, webView: webView)
                } else {
                    self.clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
                    DownloadManager.shared.webResumeUnavailable(id)
                }
            }
        }
    }

    /// Resume a failed/paused page download using the same WebKit session and request state.
    @discardableResult
    func resume(_ id: UUID) -> Bool {
        guard !pendingResumes.contains(id),
              let record = resumable[id],
              let data = try? Data(contentsOf: record.fileURL), !data.isEmpty else {
            discardResume(id)
            return false
        }
        pendingResumes.insert(id)
        let pendingWatchdog = DispatchWorkItem { [weak self] in
            guard let self = self, self.pendingResumes.remove(id) != nil else { return }
            self.resumeWatchdogs[id] = nil
            self.discardResume(id)
            DownloadManager.shared.webFailed(
                id,
                message: "WebKit did not restart this page download. Tap Retry to start it again."
            )
        }
        resumeWatchdogs[id] = pendingWatchdog
        DispatchQueue.main.asyncAfter(deadline: .now() + resumeStartTimeout, execute: pendingWatchdog)
        record.webView.resumeDownload(fromResumeData: data) { [weak self] download in
            guard let self = self else { download.cancel(nil); return }
            self.cancelResumeWatchdog(id)
            guard self.pendingResumes.remove(id) != nil, self.resumable[id] != nil else {
                download.cancel(nil)
                return
            }
            let entry = Entry(id: id, download: download)
            entry.webView = record.webView
            entry.expected = record.expected
            entry.encoded = record.encoded
            entry.isResuming = true
            entry.previousTempDirectories = record.tempDirectories
            let key = ObjectIdentifier(download)
            self.entries[key] = entry
            download.delegate = self
            self.discardResume(id, cleanTempDirectories: false)
            self.scheduleResumeWatchdog(for: entry, key: key)
        }
        return true
    }

    /// Cancels a WebKit download permanently (remove row). No resume data is retained.
    func cancel(_ id: UUID) {
        cancelResumeWatchdog(id)
        discardResume(id)
        guard let found = entries.first(where: { $0.value.id == id }) else { return }
        entries[found.key] = nil
        found.value.observation = nil
        found.value.download.cancel(nil)
        clean(found.value.previousTempDirectories + (found.value.temp.map { [$0.deletingLastPathComponent()] } ?? []))
    }

    private func storeResumeData(_ data: Data, for entry: Entry, webView: WKWebView) {
        let fileURL = Self.resumeDirectory.appendingPathComponent("\(entry.id.uuidString).resume")
        do {
            try FileManager.default.createDirectory(at: Self.resumeDirectory, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            let directories = entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? [])
            resumable[entry.id] = ResumeRecord(fileURL: fileURL, webView: webView,
                                               expected: entry.expected, encoded: entry.encoded,
                                               tempDirectories: Array(Set(directories)))
            pruneResumableRecords()
            if resumable[entry.id] != nil { DownloadManager.shared.webResumeSaved(entry.id) }
        } catch {
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.webResumeUnavailable(entry.id)
        }
    }

    /// Keep the memory cost of retained WKWebViews bounded. Older resumable rows fall back to Retry.
    private func pruneResumableRecords() {
        while resumable.count > maxRetainedWebViews,
              let oldest = resumable.min(by: { $0.value.createdAt < $1.value.createdAt })?.key {
            discardResume(oldest)
            DownloadManager.shared.webResumeUnavailable(oldest)
        }
    }

    private func discardResume(_ id: UUID, cleanTempDirectories: Bool = true) {
        pendingResumes.remove(id)
        guard let record = resumable.removeValue(forKey: id) else { return }
        try? FileManager.default.removeItem(at: record.fileURL)
        if cleanTempDirectories { clean(record.tempDirectories) }
    }

    private func cancelResumeWatchdog(_ id: UUID) {
        resumeWatchdogs.removeValue(forKey: id)?.cancel()
    }

    private func scheduleResumeWatchdog(for entry: Entry, key: ObjectIdentifier) {
        let id = entry.id
        let watchdog = DispatchWorkItem { [weak self, weak entry] in
            guard let self = self, let entry = entry,
                  self.entries[key] === entry,
                  entry.isResuming,
                  entry.download.progress.completedUnitCount == 0 else { return }
            self.entries[key] = nil
            entry.observation = nil
            entry.download.cancel(nil)
            self.clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            self.resumeWatchdogs[id] = nil
            DownloadManager.shared.webFailed(
                id,
                message: "Page download resumed but no data arrived. Tap Retry to restart from the beginning."
            )
        }
        resumeWatchdogs[id] = watchdog
        DispatchQueue.main.asyncAfter(deadline: .now() + resumeStartTimeout, execute: watchdog)
    }

    private func clean(_ directories: [URL]) {
        for directory in Set(directories) { try? FileManager.default.removeItem(at: directory) }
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

        // The server says the body is empty: nothing to save, drop the list entry again.
        if response.expectedContentLength == 0 {
            entries[ObjectIdentifier(download)] = nil
            completionHandler(nil)
            let id = entry.id
            DispatchQueue.main.async { DownloadManager.shared.remove(id, deleteFile: false) }
            return
        }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EyeLoaderWeb", isDirectory: true)
            .appendingPathComponent(entry.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = DownloadManager.sanitize(suggestedFilename)
        let destination = dir.appendingPathComponent("\(UUID().uuidString)-\(name)")
        entry.temp = destination
        if !entry.previousTempDirectories.contains(dir) { entry.previousTempDirectories.append(dir) }

        let http = response as? HTTPURLResponse
        let encoding = (http?.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
        if !(encoding.isEmpty || encoding == "identity") { entry.encoded = true }
        // A resumed response may describe only the remaining range, not the original full entity.
        if !entry.isResuming && response.expectedContentLength > 0 { entry.expected = response.expectedContentLength }

        let id = entry.id
        DownloadManager.shared.webNamed(id, name: name, mime: response.mimeType, total: entry.expected)
        entry.observation = download.progress.observe(\.completedUnitCount) { [weak self] progress, _ in
            let bytes = progress.completedUnitCount
            DispatchQueue.main.async {
                if bytes > 0 { self?.cancelResumeWatchdog(id) }
                DownloadManager.shared.webProgress(id, bytes: bytes)
            }
        }
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(download)) else { return }
        cancelResumeWatchdog(entry.id)
        entry.observation = nil

        var size: Int64 = 0
        if let path = entry.temp?.path,
           let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let number = attrs[.size] as? NSNumber {
            size = number.int64Value
        }
        if size == 0 {
            // Finished without any data: remove the entry and the empty file, keep nothing.
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.remove(entry.id, deleteFile: false)
            return
        }
        // With Content-Encoding the on-disk size can differ from Content-Length: skip the size check then.
        DownloadManager.shared.webFinished(entry.id, file: entry.temp, expected: entry.encoded ? -1 : entry.expected)
        clean(entry.previousTempDirectories)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        guard let entry = entries[key] else { return }
        cancelResumeWatchdog(entry.id)
        // The explicit cancel completion handler owns pause finalization and avoids racing this delegate callback.
        if entry.isCancellingForPause { return }
        entries[key] = nil
        entry.observation = nil

        let ns = error as NSError
        let cancelled = ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled
        if entry.isResuming {
            // Do not loop forever by saving another resume token after WebKit has already
            // rejected a resume attempt. The row becomes explicitly retryable from byte zero.
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.webFailed(
                entry.id,
                message: "WebKit rejected the saved resume data. Tap Retry to start the download again from the beginning."
            )
            return
        }
        if let resumeData = resumeData, !resumeData.isEmpty, let webView = entry.webView {
            storeResumeData(resumeData, for: entry, webView: webView)
            return
        }

        clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
        let receivedBytes = download.progress.completedUnitCount
        if receivedBytes == 0 {
            if entry.isResuming {
                DownloadManager.shared.webFailed(
                    entry.id,
                    message: "WebKit could not continue this page download. Tap Retry to start it again from the beginning."
                )
            } else {
                DownloadManager.shared.remove(entry.id, deleteFile: false)
                if !cancelled { DownloadManager.shared.showToast("Download failed: no data received") }
            }
            return
        }
        DownloadManager.shared.webFailed(entry.id, message: cancelled
            ? "Cancelled. Tap retry to download again."
            : ns.localizedDescription)
    }

}
