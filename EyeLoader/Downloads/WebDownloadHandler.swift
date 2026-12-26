import WebKit

/// Bridges WKDownload (downloads that WebKit itself converts from a navigation) into the download list.
///
/// Why: APK sites (Rexdl, LiteAPK ...) use one-time / expiring / cookie-bound links. Re-requesting such a link
/// from our own URLSession fails or burns the link. With `.download` WebKit continues the very same request and
/// response, with the page's cookies, referer and POST body, so it works like Safari.
///
/// Pause cancels the transfer. Resume / Retry starts a fresh WKDownload from byte zero in the originating
/// WKWebView (same cookies and session). WebKit's opaque resume data is deliberately not used. Only GET
/// requests without a body are repeated.
final class WebDownloadHandler: NSObject, WKDownloadDelegate {
    private final class Entry {
        let id: UUID
        let download: WKDownload
        let isRestart: Bool
        var temp: URL?
        var expected: Int64 = -1
        var encoded = false
        var observation: NSKeyValueObservation?
        var lastProgressBytes: Int64 = 0

        init(id: UUID, download: WKDownload, isRestart: Bool) {
            self.id = id
            self.download = download
            self.isRestart = isRestart
        }
    }

    private final class Session {
        /// Strong reference: the session must outlive a closed popup tab.
        let webView: WKWebView
        let request: URLRequest?
        let pageURL: URL?
        var mimeType: String?

        init(webView: WKWebView, request: URLRequest?, pageURL: URL?) {
            self.pageURL = pageURL
            self.webView = webView
            self.request = request
        }
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    private var sessions: [UUID: Session] = [:]
    /// Restarts that have not returned a WKDownload yet. A late callback with an old token is cancelled.
    private var restartTokens: [UUID: UUID] = [:]
    /// Bounds a restart that never starts, or stops making progress.
    private var watchdogs: [UUID: DispatchWorkItem] = [:]
    private let restartTimeout: TimeInterval = 45

    override init() {
        super.init()
        let fm = FileManager.default
        // Left over from earlier builds that stored WebKit resume data.
        let oldResume = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("EyeLoaderWebResume", isDirectory: true)
        try? fm.removeItem(at: oldResume)
        // In-progress destinations belong to a dead process-local WKDownload.
        try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("EyeLoaderWeb", isDirectory: true))
    }

    /// The originating WKWebView is still alive for this row.
    func hasSession(_ id: UUID) -> Bool { sessions[id] != nil }

    func canRestart(_ id: UUID) -> Bool { safeRequest(id) != nil }

    private func safeRequest(_ id: UUID) -> URLRequest? {
        guard let request = sessions[id]?.request,
              (request.httpMethod ?? "GET").uppercased() == "GET",
              request.httpBody == nil,
              request.httpBodyStream == nil,
              let scheme = request.url?.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return request
    }

    /// Call on the main thread from the web view's `didBecome download` callbacks.
    func adopt(_ download: WKDownload, pageURL: URL?) {
        let url = download.originalRequest?.url ?? pageURL
        let id = DownloadManager.shared.webBegin(url: url)
        if let webView = download.webView {
            sessions[id] = Session(webView: webView, request: download.originalRequest, pageURL: pageURL)
        }
        entries[ObjectIdentifier(download)] = Entry(id: id, download: download, isRestart: false)
        download.delegate = self
    }

    func pause(_ id: UUID) {
        let bytes = stop(id)
        DownloadManager.shared.webResumeSaved(id, bytes: bytes)
    }

    /// Resume / Retry: a fresh GET from byte zero through the original WKWebView.
    func restart(_ id: UUID) {
        guard restartTokens[id] == nil else { return }
        stop(id)
        guard let session = sessions[id], var request = safeRequest(id) else {
            DownloadManager.shared.webFailed(
                id,
                message: "This page request cannot be safely repeated. Start the download again from the page."
            )
            return
        }
        request.setValue(nil, forHTTPHeaderField: "Range")
        request.setValue(nil, forHTTPHeaderField: "If-Range")
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let token = UUID()
        restartTokens[id] = token
        DownloadManager.shared.webRestartingFromBeginning(id)
        armWatchdog(id)
        session.webView.startDownload(using: request) { [weak self] download in
            guard let self = self, self.restartTokens[id] == token else {
                download.cancel(nil)
                return
            }
            self.restartTokens[id] = nil
            self.entries[ObjectIdentifier(download)] = Entry(id: id, download: download, isRestart: true)
            download.delegate = self
        }
    }

    /// Cancels a WebKit download permanently (row removed).
    func cancel(_ id: UUID) {
        stop(id)
        sessions[id] = nil
    }

    /// Stops any active or pending transfer for a row and returns the bytes it had received.
    @discardableResult
    private func stop(_ id: UUID) -> Int64 {
        watchdogs.removeValue(forKey: id)?.cancel()
        restartTokens[id] = nil
        var bytes: Int64 = 0
        for (key, entry) in entries where entry.id == id {
            entries[key] = nil
            entry.observation = nil
            bytes = entry.download.progress.completedUnitCount
            let temp = entry.temp
            entry.download.cancel { _ in
                if let temp = temp { try? FileManager.default.removeItem(at: temp) }
            }
        }
        return bytes
    }

    private func fail(_ id: UUID, message: String) {
        stop(id)
        DownloadManager.shared.webFailed(id, message: message)
    }

    private func armWatchdog(_ id: UUID) {
        watchdogs.removeValue(forKey: id)?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            // Read Progress directly too, in case an observation callback has not arrived yet.
            if let entry = self.entries.values.first(where: { $0.id == id }),
               entry.download.progress.completedUnitCount > entry.lastProgressBytes {
                entry.lastProgressBytes = entry.download.progress.completedUnitCount
                self.armWatchdog(id)
                return
            }
            self.fail(id, message: "The restarted download did not make progress. Tap Retry to try again.")
        }
        watchdogs[id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + restartTimeout, execute: work)
    }

    // MARK: WKDownloadDelegate

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let key = ObjectIdentifier(download)
        guard let entry = entries[key] else {
            completionHandler(nil)
            return
        }

        let http = response as? HTTPURLResponse
        var problem: String?
        if response.expectedContentLength == 0 {
            problem = "The server returned an empty response. Tap Retry to try again."
        } else if entry.isRestart, let status = http?.statusCode,
                  status == 206 || !(200..<300).contains(status) {
            problem = "The server answered HTTP \(status) to the restart. The link may have expired; start the download again from the page."
        } else if entry.isRestart, response.mimeType == "text/html",
                  let original = sessions[entry.id]?.mimeType, original != "text/html" {
            problem = "The server sent a web page instead of the file. The link has probably expired; start the download again from the page."
        }
        if let problem = problem {
            completionHandler(nil)
            fail(entry.id, message: problem)
            return
        }
        if !entry.isRestart { sessions[entry.id]?.mimeType = response.mimeType }

        if response.expectedContentLength > 0 && canRestart(entry.id) {
            tryHandOff(entry, response: response, name: suggestedFilename, completionHandler: completionHandler)
        } else {
            beginWebDownload(entry, response: response, name: suggestedFilename, completionHandler: completionHandler)
        }
    }

    /// Moves the row to the URLSession engine only when the server proves it honours Range.
    /// WebKit waits for the destination meanwhile and carries on itself if the test fails.
    private func tryHandOff(_ entry: Entry, response: URLResponse, name: String,
                            completionHandler: @escaping (URL?) -> Void) {
        let key = ObjectIdentifier(entry.download)
        let expected = response.expectedContentLength
        guard let session = sessions[entry.id], let url = response.url ?? session.request?.url else {
            beginWebDownload(entry, response: response, name: name, completionHandler: completionHandler)
            return
        }
        var decided = false
        let decide: ([String: String], HTTPURLResponse?) -> Void = { [weak self] headers, verified in
            guard !decided else { return }
            decided = true
            guard let self = self, self.entries[key] === entry else {
                completionHandler(nil)
                return
            }
            guard let probe = verified else {
                self.beginWebDownload(entry, response: response, name: name, completionHandler: completionHandler)
                return
            }
            self.entries[key] = nil
            self.sessions[entry.id] = nil
            self.watchdogs.removeValue(forKey: entry.id)?.cancel()
            completionHandler(nil)
            DownloadManager.shared.webHandOff(entry.id, url: url, headers: headers,
                                              fileName: name, mime: response.mimeType, probe: probe)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { decide([:], nil) }

        let webView = session.webView
        var carried: [String: String] = [:]
        for field in ["Referer", "Accept", "Accept-Language"] {
            if let value = session.request?.value(forHTTPHeaderField: field) { carried[field] = value }
        }
        // Credentials never follow a redirect to another host.
        if session.request?.url?.host == url.host,
           let auth = session.request?.value(forHTTPHeaderField: "Authorization") {
            carried["Authorization"] = auth
        }
        if carried["Referer"] == nil, let page = session.pageURL,
           let scheme = page.scheme, scheme.hasPrefix("http"), let host = page.host {
            carried["Referer"] = "\(scheme)://\(host)/"
        }
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
            webView.evaluateJavaScript("navigator.userAgent") { value, _ in
                var headers = carried
                if let agent = value as? String, !agent.isEmpty { headers["User-Agent"] = agent }
                if let cookie = DownloadManager.cookieHeader(for: url, cookies: cookies) { headers["Cookie"] = cookie }
                var probe = URLRequest(url: url)
                probe.timeoutInterval = 10
                for (field, text) in headers { probe.setValue(text, forHTTPHeaderField: field) }
                probe.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                probe.setValue("bytes=0-0", forHTTPHeaderField: "Range")
                let request = probe
                let found = headers
                Task {
                    let reply = await LinkProber().run(request)
                    await MainActor.run {
                        let range = reply?.value(forHTTPHeaderField: "Content-Range")?
                            .trimmingCharacters(in: .whitespaces).lowercased()
                        let encoding = (reply?.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
                        let verified = reply?.statusCode == 206 && range == "bytes 0-0/\(expected)"
                            && (encoding.isEmpty || encoding == "identity")
                        decide(found, verified ? reply : nil)
                    }
                }
            }
        }
    }

    private func beginWebDownload(_ entry: Entry, response: URLResponse, name suggestedFilename: String,
                                  completionHandler: @escaping (URL?) -> Void) {
        let download = entry.download
        let key = ObjectIdentifier(download)
        let http = response as? HTTPURLResponse

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EyeLoaderWeb", isDirectory: true)
            .appendingPathComponent(entry.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = DownloadManager.sanitize(suggestedFilename)
        let destination = dir.appendingPathComponent("\(UUID().uuidString)-\(name)")
        entry.temp = destination

        let encoding = (http?.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
        entry.encoded = !(encoding.isEmpty || encoding == "identity")
        if response.expectedContentLength > 0 { entry.expected = response.expectedContentLength }

        let id = entry.id
        DownloadManager.shared.webNamed(id, name: name, mime: response.mimeType, total: entry.expected)
        entry.observation = download.progress.observe(\.completedUnitCount) { [weak self, weak entry] progress, _ in
            let bytes = progress.completedUnitCount
            DispatchQueue.main.async {
                guard let self = self, let entry = entry, self.entries[key] === entry else { return }
                if entry.isRestart && bytes > entry.lastProgressBytes {
                    entry.lastProgressBytes = bytes
                    self.armWatchdog(id)
                }
                DownloadManager.shared.webProgress(id, bytes: bytes)
            }
        }
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(download)) else { return }
        watchdogs.removeValue(forKey: entry.id)?.cancel()
        entry.observation = nil

        var size: Int64 = 0
        if let path = entry.temp?.path,
           let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let number = attrs[.size] as? NSNumber {
            size = number.int64Value
        }
        if size == 0 {
            if let temp = entry.temp { try? FileManager.default.removeItem(at: temp) }
            DownloadManager.shared.webFailed(
                entry.id,
                message: "The server finished the download without any file data. Tap Retry to try again."
            )
            return
        }
        // With Content-Encoding the on-disk size can differ from Content-Length: skip the size check then.
        DownloadManager.shared.webFinished(entry.id, file: entry.temp, expected: entry.encoded ? -1 : entry.expected)
        // Keep the session when saving failed, so Retry stays in WebKit.
        if DownloadManager.shared.items.first(where: { $0.id == entry.id })?.status == .completed {
            sessions[entry.id] = nil
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let entry = entries.removeValue(forKey: ObjectIdentifier(download)) else { return }
        watchdogs.removeValue(forKey: entry.id)?.cancel()
        entry.observation = nil
        if let temp = entry.temp { try? FileManager.default.removeItem(at: temp) }
        DownloadManager.shared.webFailed(
            entry.id,
            message: "\(error.localizedDescription) Tap Retry to start again from the beginning."
        )
    }
}
