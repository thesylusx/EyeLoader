import WebKit

/// Bridges WKDownload (downloads that WebKit itself converts from a navigation) into the download list.
///
/// Why: APK sites (Rexdl, LiteAPK ...) use one-time / expiring / cookie-bound links. Re-requesting such a link
/// from our own URLSession fails or burns the link. With `.download` WebKit continues the very same request and
/// response, with the page's cookies, referer and POST body, so it works like Safari.
/// Trade-off: these downloads are single-stream. WebKit resume data is used for pause and recoverable failures
/// while the originating WKWebView remains alive; it cannot be restored after process relaunch.
///
/// Empty or invalid responses remain visible as Failed; safe GET resumes may restart once from byte zero.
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
        var lastProgressBytes: Int64 = 0
        var isRestartingFromBeginning = false
        var originalRequest: URLRequest?
        var previousTempDirectories: [URL] = []

        init(id: UUID, download: WKDownload) {
            self.id = id
            self.download = download
            self.originalRequest = download.originalRequest
        }
    }

    private final class ResumeRecord {
        let fileURL: URL
        let webView: WKWebView
        let expected: Int64
        let encoded: Bool
        let bytes: Int64
        let originalRequest: URLRequest?
        let tempDirectories: [URL]
        let createdAt = Date()

        init(fileURL: URL, webView: WKWebView, expected: Int64, encoded: Bool,
             bytes: Int64, originalRequest: URLRequest?, tempDirectories: [URL]) {
            self.fileURL = fileURL
            self.webView = webView
            self.expected = expected
            self.encoded = encoded
            self.bytes = bytes
            self.originalRequest = originalRequest
            self.tempDirectories = tempDirectories
        }
    }

    private final class RestartRecord {
        let webView: WKWebView
        let originalRequest: URLRequest
        var expected: Int64
        var encoded: Bool
        var tempDirectories: [URL]

        init(webView: WKWebView, originalRequest: URLRequest, expected: Int64,
             encoded: Bool, tempDirectories: [URL] = []) {
            self.webView = webView
            self.originalRequest = originalRequest
            self.expected = expected
            self.encoded = encoded
            self.tempDirectories = tempDirectories
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    // Resume data is process/session-bound. Keep a separate original-request fallback even
    // after the opaque token is consumed, so Retry never silently switches WebKit to URLSession.
    private var resumable: [UUID: ResumeRecord] = [:]
    private var restartable: [UUID: RestartRecord] = [:]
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

    /// True when a failed/paused page download can be safely replayed as a fresh GET
    /// through the original WKWebView session, even if WebKit supplied no resume token.
    func canRestart(_ id: UUID) -> Bool {
        guard let record = restartable[id] else { return false }
        let method = (record.originalRequest.httpMethod ?? "GET").uppercased()
        return method == "GET"
            && record.originalRequest.httpBody == nil
            && record.originalRequest.httpBodyStream == nil
            && ["http", "https"].contains(record.originalRequest.url?.scheme?.lowercased() ?? "")
    }

    /// Call on the main thread from the web view's `didBecome download` callbacks.
    func adopt(_ download: WKDownload, pageURL: URL?) {
        let url = download.originalRequest?.url ?? pageURL
        let id = DownloadManager.shared.webBegin(url: url)
        let entry = Entry(id: id, download: download)
        entry.webView = download.webView
        entries[ObjectIdentifier(download)] = entry
        rememberRestartRequest(for: entry)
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
        // A second tap while the same resume/restart is already being handled must not
        // be interpreted by DownloadManager as permission to switch download engines.
        if pendingResumes.contains(id) { return true }

        guard let record = resumable[id],
              let data = try? Data(contentsOf: record.fileURL), !data.isEmpty else {
            if let fallback = restartable[id], canRestart(id),
               restartFromBeginning(fallback, id: id) {
                discardResume(id, cleanTempDirectories: false)
                return true
            }
            discardResume(id)
            return false
        }
        pendingResumes.insert(id)
        let pendingWatchdog = DispatchWorkItem { [weak self] in
            guard let self = self, self.pendingResumes.remove(id) != nil else { return }
            self.resumeWatchdogs[id] = nil
            let record = self.restartable[id]
            if let record, self.restartFromBeginning(record, id: id) {
                self.discardResume(id, cleanTempDirectories: false)
                return
            }
            self.discardResume(id)
            DownloadManager.shared.webFailed(
                id,
                message: "Resume failed; WebKit did not restart the download and the original request could not be safely replayed. Tap Retry to try again."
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
            entry.lastProgressBytes = download.progress.completedUnitCount
            entry.originalRequest = record.originalRequest
            entry.previousTempDirectories = record.tempDirectories
            let key = ObjectIdentifier(download)
            self.entries[key] = entry
            self.rememberRestartRequest(for: entry)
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
        restartable[id] = nil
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
                                               bytes: entry.download.progress.completedUnitCount,
                                               originalRequest: entry.originalRequest ?? entry.download.originalRequest,
                                               tempDirectories: Array(Set(directories)))
            rememberRestartRequest(for: entry, webView: webView, tempDirectories: directories)
            pruneResumableRecords()
            if let record = resumable[entry.id] {
                DownloadManager.shared.webResumeSaved(entry.id, bytes: record.bytes)
            }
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

    private func rememberRestartRequest(for entry: Entry, webView: WKWebView? = nil,
                                         tempDirectories: [URL]? = nil) {
        guard let request = entry.originalRequest ?? entry.download.originalRequest,
              let view = webView ?? entry.webView else { return }
        restartable[entry.id] = RestartRecord(
            webView: view,
            originalRequest: request,
            expected: entry.expected,
            encoded: entry.encoded,
            tempDirectories: tempDirectories ?? entry.previousTempDirectories
        )
    }


    /// Starts a fresh GET when the resume callback itself never returns a WKDownload.
    @discardableResult
    private func restartFromBeginning(_ record: RestartRecord, id: UUID) -> Bool {
        var request = record.originalRequest
        let method = (request.httpMethod ?? "GET").uppercased()
        guard method == "GET",
              request.httpBody == nil,
              request.httpBodyStream == nil,
              let scheme = request.url?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return false }

        request.setValue(nil, forHTTPHeaderField: "Range")
        request.setValue(nil, forHTTPHeaderField: "If-Range")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        clean(record.tempDirectories)
        DownloadManager.shared.webRestartingFromBeginning(id)
        let freshRequest = request
        record.webView.startDownload(using: freshRequest) { [weak self] download in
            guard let self = self else {
                download.cancel(nil)
                return
            }
            let restarted = Entry(id: id, download: download)
            restarted.webView = record.webView
            restarted.originalRequest = freshRequest
            restarted.expected = record.expected
            restarted.encoded = record.encoded
            restarted.isRestartingFromBeginning = true
            let key = ObjectIdentifier(download)
            self.entries[key] = restarted
            self.rememberRestartRequest(for: restarted)
            download.delegate = self
            self.scheduleResumeWatchdog(for: restarted, key: key)
        }
        return true
    }

    /// Starts one clean GET through the original WKWebView when WebKit's opaque resume
    /// data is rejected, stalls, or completes without data. Non-GET requests are never
    /// replayed automatically because doing so could repeat a non-idempotent operation.
    @discardableResult
    private func restartFromBeginning(_ entry: Entry, key: ObjectIdentifier? = nil) -> Bool {
        guard let webView = entry.webView,
              var request = entry.originalRequest else { return false }
        let method = (request.httpMethod ?? "GET").uppercased()
        guard method == "GET",
              request.httpBody == nil,
              request.httpBodyStream == nil,
              let scheme = request.url?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return false }

        rememberRestartRequest(for: entry)
        if let key = key { entries[key] = nil }
        cancelResumeWatchdog(entry.id)
        entry.observation = nil
        entry.download.cancel(nil)
        clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))

        // The new WKDownload must be a full request, not a second range continuation.
        request.setValue(nil, forHTTPHeaderField: "Range")
        request.setValue(nil, forHTTPHeaderField: "If-Range")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        DownloadManager.shared.webRestartingFromBeginning(entry.id)
        let freshRequest = request

        webView.startDownload(using: freshRequest) { [weak self] download in
            guard let self = self else {
                download.cancel(nil)
                return
            }
            let restarted = Entry(id: entry.id, download: download)
            restarted.webView = webView
            restarted.originalRequest = freshRequest
            restarted.expected = entry.expected
            restarted.isRestartingFromBeginning = true
            restarted.previousTempDirectories = []
            let newKey = ObjectIdentifier(download)
            self.entries[newKey] = restarted
            self.rememberRestartRequest(for: restarted)
            download.delegate = self
            self.scheduleResumeWatchdog(for: restarted, key: newKey)
        }
        return true
    }

    private func scheduleResumeWatchdog(for entry: Entry, key: ObjectIdentifier) {
        let id = entry.id
        cancelResumeWatchdog(id)
        let watchdog = DispatchWorkItem { [weak self, weak entry] in
            guard let self = self, let entry = entry,
                  self.entries[key] === entry,
                  entry.isResuming || entry.isRestartingFromBeginning else { return }
            let currentBytes = entry.download.progress.completedUnitCount
            // This is an inactivity watchdog, not merely a zero-byte check. A resumed
            // WKDownload can report a non-zero Progress value and then stall forever.
            guard currentBytes > entry.lastProgressBytes else {
                self.entries[key] = nil
                entry.observation = nil
                entry.download.cancel(nil)
                self.clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
                self.resumeWatchdogs[id] = nil
                if entry.isResuming && self.restartFromBeginning(entry) { return }
                DownloadManager.shared.webFailed(
                    id,
                    message: entry.isRestartingFromBeginning
                        ? "The fresh download restart made no progress. Tap Retry to try again."
                        : "Page download made no progress, and WebKit could not safely restart the original request. Tap Retry to try again."
                )
                return
            }
            entry.lastProgressBytes = currentBytes
            self.scheduleResumeWatchdog(for: entry, key: key)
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

        // Do not silently remove a row based only on expectedContentLength. Some resumed
        // WebKit responses report zero/unknown length even when the transfer is recoverable.
        // Keep the row visible and let Retry fall back to a fresh request.
        if response.expectedContentLength == 0 {
            let key = ObjectIdentifier(download)
            completionHandler(nil)
            if entry.isResuming && restartFromBeginning(entry, key: key) { return }
            entries[key] = nil
            cancelResumeWatchdog(entry.id)
            entry.observation = nil
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.webFailed(
                entry.id,
                message: entry.isRestartingFromBeginning
                    ? "The fresh download restart returned an empty response. Tap Retry to try again."
                    : "The server returned an empty response. Tap Retry to try the download again."
            )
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
        let key = ObjectIdentifier(download)
        entry.observation = download.progress.observe(\.completedUnitCount) { [weak self, weak entry] progress, _ in
            let bytes = progress.completedUnitCount
            DispatchQueue.main.async {
                guard let self = self, let entry = entry, self.entries[key] === entry else { return }
                if (entry.isResuming || entry.isRestartingFromBeginning) && bytes > entry.lastProgressBytes {
                    entry.lastProgressBytes = bytes
                    self.scheduleResumeWatchdog(for: entry, key: key)
                }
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
            // A resumed WKDownload can report success with an empty destination when its
            // opaque resume token is rejected by the server. Replay only a safe GET request
            // through the same WKWebView session, once, with Range headers removed.
            if entry.isResuming && restartFromBeginning(entry) { return }
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.webFailed(
                entry.id,
                message: entry.isRestartingFromBeginning
                    ? "The fresh download restart finished without file data. Tap Retry to try again."
                    : "The server finished the download without any file data. Tap Retry to try again."
            )
            return
        }
        // With Content-Encoding the on-disk size can differ from Content-Length: skip the size check then.
        DownloadManager.shared.webFinished(entry.id, file: entry.temp, expected: entry.encoded ? -1 : entry.expected)
        restartable[entry.id] = nil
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
            // Resume data is opaque and WebKit owns its Range/If-Range request. If WebKit
            // rejects it, make one safe GET restart in the originating WKWebView session.
            if restartFromBeginning(entry) { return }
            clean(entry.previousTempDirectories + (entry.temp.map { [$0.deletingLastPathComponent()] } ?? []))
            DownloadManager.shared.webFailed(
                entry.id,
                message: "Resume failed; the original request could not be safely restarted. Tap Retry to try again."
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
                DownloadManager.shared.webFailed(
                    entry.id,
                    message: cancelled
                        ? "The page download was cancelled. Tap Retry to try again."
                        : "The page download failed before receiving data. Tap Retry to try again."
                )
            }
            return
        }
        DownloadManager.shared.webFailed(entry.id, message: cancelled
            ? "Cancelled. Tap retry to download again."
            : ns.localizedDescription)
    }

}
