import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum DownloadRenameError: LocalizedError {
    case itemNotFound
    case notCompleted
    case fileMissing
    case emptyName
    case leadingDot
    case invalidCharacters
    case filenameTooLong
    case duplicateName
    case moveFailed(String)
    case persistenceFailed(String)
    case rollbackFailed(persistence: String, rollback: String)

    var errorDescription: String? {
        switch self {
        case .itemNotFound:
            return "This download is no longer in the list."
        case .notCompleted:
            return "Only completed downloads can be renamed."
        case .fileMissing:
            return "The downloaded file could not be found."
        case .emptyName:
            return "Enter a filename."
        case .leadingDot:
            return "Filenames cannot start with a dot."
        case .invalidCharacters:
            return "The filename contains characters that are not allowed."
        case .filenameTooLong:
            return "The filename must be 255 bytes or fewer."
        case .duplicateName:
            return "A file with that name already exists."
        case .moveFailed(let reason):
            return "Could not rename the downloaded file: \(reason)"
        case .persistenceFailed(let reason):
            return "The file was renamed, but the download list could not be saved: \(reason). The rename was rolled back."
        case .rollbackFailed(let persistence, let rollback):
            return "The download list could not be saved (\(persistence)), and the file could not be restored (\(rollback))."
        }
    }
}

/// Download engine.
///
/// - One background `URLSession` (survives app suspension / relaunch).
/// - Each file is probed with `Range: bytes=0-0`; if the server supports ranges and the file is big enough it is
///   split into 2-4 parts that download in parallel, otherwise a single stream is used. If a server ignores the
///   Range header (HTTP 200 instead of 206) the item silently falls back to a single stream.
/// - Parts are stored in Application Support, merged into Documents/Downloads (visible in the Files app).
/// - Strict integrity: every part and the merged file must match the expected byte count, otherwise retry / fail.
/// - Pause: background URLSession tasks are suspended in place so iOS retains their in-progress state; Resume
///   reactivates those same tasks. Connectivity failures may still provide resume data, which is saved and reused.
///   If a task no longer exists after relaunch, its unfinished part is safely recreated from its original range.
///   Permanent link problems (HTTP 401 / 403 / 404 / 410) fail at once with a clear message instead of retrying.
/// - Downloads started by a page click (attachment / non-displayable response) are handled by WebKit itself
///   (see WebDownloadHandler) so one-time links keep working. WebKit resume data supports pause / recoverable
///   network failures while the originating WKWebView remains alive; it cannot be restored after process relaunch.
/// - HLS rows (see HLSDownloader) are such web rows too, flagged `hls`: they never enter the file engine
///   (no probe, no parts, no resume data, no Retry); a new attempt starts from the video list on the page.
/// - All mutable state is touched on the main thread only. Delegate callbacks hop to main.
final class DownloadManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DownloadManager()

    static let sessionID = "com.eyeloader.app.downloads"
    static let clipboardKey = "eyeloader.clipboardDetect"

    private static let maxActive = 3
    private static let maxParts = 4
    private static let minPartedSize: Int64 = 2 * 1024 * 1024
    private static let bigFileSize: Int64 = 16 * 1024 * 1024
    private static let maxRetries = 3
    private static let pausedTaskNote = "Paused transfer retained by iOS; Resume will continue existing tasks"
    private static let fallbackUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    /// Link types worth offering from the clipboard (m3u8 is intentionally absent, see M4).
    private static let linkExtensions: Set<String> = [
        "mp4", "m4v", "mov", "mkv", "webm", "avi", "flv", "3gp",
        "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus",
        "zip", "rar", "7z", "tar", "gz", "pdf", "apk", "ipa", "dmg", "iso", "exe", "msi",
        "jpg", "jpeg", "png", "gif", "webp", "heic",
        "doc", "docx", "xls", "xlsx", "ppt", "pptx", "epub", "torrent"
    ]

    // MARK: Published state

    @Published private(set) var items: [DownloadItem] = []
    /// Live received bytes per item (throttled). Falls back to finished parts when absent.
    @Published private(set) var received: [UUID: Int64] = [:]
    /// Short top banner text ("Download added", "Saved", ...).
    @Published var toast: String?
    /// A downloadable link found on the clipboard, waiting for the user's answer.
    @Published var clipboardCandidate: URL?

    /// Set by AppDelegate when iOS wakes the app for background session events.
    var backgroundCompletionHandler: (() -> Void)?

    /// Receives WKDownloads created by the web view (page-click downloads).
    let webHandler = WebDownloadHandler()

    // MARK: Private state (main thread only)

    private var session: URLSession!
    private var live = Set<String>()                 // "<itemID>#<partIndex>" of tasks that are running
    private var liveBytes: [String: Int64] = [:]
    private var lastPublish: [UUID: Date] = [:]
    private var mergingIDs = Set<UUID>()
    /// Keys of tasks that were started from saved resume data (to tell "server refused resuming" from a normal error).
    private var resumedKeys = Set<String>()
    /// Prevents an immediate Resume tap from racing the asynchronous task-suspension pass.
    private var pendingSuspensions = Set<UUID>()
    private var lastChangeCount = -1
    private var toastWork: DispatchWorkItem?

    // MARK: Paths

    private static var supportDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("EyeLoaderDownloads", isDirectory: true)
    }

    /// Documents/Downloads: visible in Files > On My iPhone > EyeLoader (UIFileSharingEnabled).
    static var downloadsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
    }

    private static var indexURL: URL { supportDir.appendingPathComponent("items.json") }
    private static func partsDir(_ id: UUID) -> URL { supportDir.appendingPathComponent(id.uuidString, isDirectory: true) }
    private static func partURL(_ id: UUID, _ index: Int) -> URL { partsDir(id).appendingPathComponent("part-\(index)") }
    private static func resumeURL(_ id: UUID, _ index: Int) -> URL { partsDir(id).appendingPathComponent("part-\(index).resume") }

    // MARK: Startup + recovery

    /// Order matters: (1) load the persisted list synchronously, (2) fix impossible states, (3) only then create the
    /// background session (iOS may deliver finished-task events immediately), (4) reconcile with the live tasks.
    override init() {
        super.init()
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.supportDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: Self.downloadsDir, withIntermediateDirectories: true)

        items = Self.loadItems()
        sanitizeLoadedItems()
        cleanupOrphanedDownloadArtifacts()

        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.httpMaximumConnectionsPerHost = 6
        config.allowsCellularAccess = true
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)

        session.getAllTasks { [weak self] tasks in
            DispatchQueue.main.async { self?.reconcile(tasks) }
        }

        // Keep the list on disk current whenever the app leaves the screen. The background session keeps the
        // transfers going; explicit Pause suspends existing tasks in place. Recoverable transfer failures may
        // still produce resume data, which is stored as soon as it arrives.
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.persist()
        }
        center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.persist()
        }
    }

    private static func loadItems() -> [DownloadItem] {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return [] }
        return decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: Self.indexURL, options: .atomic)
    }

    /// Fixes states that cannot be trusted after the app was killed.
    private func sanitizeLoadedItems() {
        let fm = FileManager.default
        for i in items.indices {
            // The originating WKWebView is process-local, so WebKit resume data cannot survive relaunch.
            if items[i].isWeb == true && items[i].status != .completed && items[i].status != .failed {
                items[i].status = .failed
                items[i].errorMessage = items[i].isHLS
                    ? "Interrupted when the app closed. Start it again from the video list on the page."
                    : "Interrupted when the app closed. Retry starts a new page download; the original WebKit session is gone."
                continue
            }
            switch items[i].status {
            case .probing:
                // The probe request died with the process: probe again.
                items[i].status = .queued
            case .completed:
                let exists: Bool
                if let name = items[i].savedFileName {
                    exists = fm.fileExists(atPath: Self.downloadsDir.appendingPathComponent(name).path)
                } else {
                    exists = false
                }
                if !exists {
                    items[i].status = .failed
                    items[i].errorMessage = "File is no longer in the Downloads folder"
                    items[i].savedFileName = nil
                    for p in items[i].parts.indices {
                        items[i].parts[p].done = false
                        items[i].parts[p].bytes = 0
                    }
                }
            default:
                break
            }
        }
        persist()
    }

    /// Removes artifacts that cannot belong to a live download after process relaunch.
    /// Completed part files and resume tokens for retryable rows are preserved.
    private func cleanupOrphanedDownloadArtifacts() {
        let fm = FileManager.default
        guard let directories = try? fm.contentsOfDirectory(
            at: Self.supportDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for directory in directories {
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let id = UUID(uuidString: directory.lastPathComponent) else { continue }
            guard let item = items.first(where: { $0.id == id }),
                  item.isWeb != true,
                  item.status != .completed else {
                try? fm.removeItem(at: directory)
                continue
            }

            guard let files = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for file in files where file.pathExtension == "dl" || file.lastPathComponent == "merged.tmp" {
                // A .dl file is an uncommitted URLSession temporary result. A merged.tmp file is
                // rebuilt from verified parts if the process stopped during a merge.
                try? fm.removeItem(at: file)
            }
        }
    }

    /// Matches the tasks iOS still has with our persisted list.
    /// Active and user-paused tasks are retained; unknown / finished tasks are cancelled.
    private func reconcile(_ tasks: [URLSessionTask]) {
        var alive = Set<String>()
        for task in tasks {
            var keep = false
            if let key = task.taskDescription,
               let parsed = Self.parseKey(key),
               let i = index(of: parsed.0),
               (items[i].status == .downloading
                || items[i].status == .paused
                || (items[i].status == .queued && items[i].note == Self.pausedTaskNote)),
               let p = items[i].parts.firstIndex(where: { $0.index == parsed.1 }),
               !items[i].parts[p].done,
               !alive.contains(key) {
                // A user-paused background task remains owned by URLSession. Keep it across
                // app relaunch and make sure it stays suspended; active items are resumed.
                let shouldRemainSuspended = items[i].status == .paused
                    || (items[i].status == .queued && items[i].note == Self.pausedTaskNote)
                if shouldRemainSuspended && task.state == .running {
                    task.suspend()
                } else if items[i].status == .downloading && task.state == .suspended {
                    task.resume()
                }
                alive.insert(key)
                liveBytes[key] = liveBytes[key] ?? 0
                keep = true
            }
            if !keep { task.cancel() }
        }
        live = alive

        // Give iOS a moment to deliver already-finished tasks before starting replacements,
        // otherwise a part could be downloaded twice.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.resumeInterrupted()
        }
    }

    private func resumeInterrupted() {
        for item in items {
            // WebKit / HLS rows have no parts or merge step of the file engine to continue.
            if item.isWeb == true { continue }
            switch item.status {
            case .downloading:
                launchPendingParts(item.id)
            case .merging:
                startMerge(item.id)
            default:
                break
            }
        }
        pump()
    }

    // MARK: Public API

    var hasFinished: Bool { items.contains { $0.status == .completed } }

    func enqueue(url: URL,
                 suggestedName: String? = nil,
                 referer: URL? = nil,
                 userAgent: String? = nil,
                 cookies: [HTTPCookie] = []) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            showToast("Only http/https links can be downloaded")
            return
        }
        if let existing = items.first(where: { $0.url == url && $0.status != .failed && $0.status != .completed }) {
            showToast("Already in the list: \(existing.fileName)")
            return
        }

        var headers: [String: String] = [:]
        if let referer = referer { headers["Referer"] = referer.absoluteString }
        if let ua = userAgent, !ua.isEmpty { headers["User-Agent"] = ua }
        if let cookie = Self.cookieHeader(for: url, cookies: cookies) { headers["Cookie"] = cookie }

        let raw = suggestedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let guess = raw.isEmpty ? url.lastPathComponent : raw
        let item = DownloadItem(url: url,
                                fileName: Self.sanitize(guess),
                                nameFromServer: !raw.isEmpty,
                                headers: headers)
        items.insert(item, at: 0)
        persist()
        showToast("Download added: \(item.fileName)")
        pump()
    }

    func pause(_ id: UUID) {
        guard let i = index(of: id), items[i].status.canPause else { return }
        if items[i].isWeb == true {
            if items[i].isHLS {
                items[i].status = .failed
                items[i].errorMessage = "Cancelled. Start it again from the video list on the page."
                persist()
                return
            }
            // Interrupted WebKit bytes are not continued; Resume starts a fresh download.
            items[i].status = .paused
            items[i].errorMessage = nil
            items[i].note = nil
            persist()
            webHandler.pause(id)
            return
        }
        items[i].status = .paused
        if !items[i].parts.isEmpty {
            // Background URLSession owns the partial download state. Suspend its tasks instead
            // of cancelling them: cancel(byProducingResumeData:) is not reliable for every
            // ranged/background transfer and may return nil.
            items[i].note = Self.pausedTaskNote
            pendingSuspensions.insert(id)
            persist()
            suspendTasks(for: id)
        } else {
            // A probe has no file task yet; retry the lightweight probe on Resume.
            items[i].note = nil
            persist()
        }
        pump()
    }

    /// Resume a paused item or retry a failed one.
    func resume(_ id: UUID) {
        guard let i = index(of: id), items[i].status.canResume else { return }
        if pendingSuspensions.contains(id) {
            showToast("Pause is still finishing. Tap Resume again shortly.")
            return
        }
        if items[i].isHLS {
            // Retrying through the file engine would only save the playlist text.
            showToast("Start this stream again from the video list on the page")
            return
        }
        if items[i].isWeb == true {
            // While the originating WKWebView is alive, never switch engines.
            if webHandler.hasSession(id) {
                webHandler.restart(id)
                return
            }
            // The page session is gone (app relaunch): use the normal engine.
            items[i].isWeb = nil
        }
        if items[i].status == .paused && !items[i].parts.isEmpty {
            // Queue the resume so the normal max-active scheduler remains authoritative.
            // Keep the note marker until startItem reattaches to the suspended tasks.
            items[i].status = .queued
            items[i].errorMessage = nil
            persist()
            pump()
            return
        }
        items[i].status = .queued
        items[i].errorMessage = nil
        items[i].note = nil
        for p in items[i].parts.indices { items[i].parts[p].retries = 0 }
        persist()
        pump()
    }

    func remove(_ id: UUID, deleteFile: Bool) {
        guard let i = index(of: id) else { return }
        let item = items[i]
        pendingSuspensions.remove(id)
        webHandler.cancel(id)
        cancelTasks(for: id)
        items.remove(at: i)
        received[id] = nil
        lastPublish[id] = nil
        let prefix = id.uuidString + "#"
        live = live.filter { !$0.hasPrefix(prefix) }
        liveBytes = liveBytes.filter { !$0.key.hasPrefix(prefix) }
        resumedKeys = resumedKeys.filter { !$0.hasPrefix(prefix) }
        try? FileManager.default.removeItem(at: Self.partsDir(id))
        if deleteFile, let name = item.savedFileName {
            try? FileManager.default.removeItem(at: Self.downloadsDir.appendingPathComponent(name))
        }
        persist()
        pump()
    }

    func clearFinished() {
        for item in items where item.status == .completed { received[item.id] = nil }
        items.removeAll { $0.status == .completed }
        persist()
    }

    func fileURL(for item: DownloadItem) -> URL? {
        guard item.status == .completed, let name = item.savedFileName else { return nil }
        let url = Self.downloadsDir.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func rename(_ id: UUID, to proposedName: String) throws {
        guard let i = index(of: id) else { throw DownloadRenameError.itemNotFound }
        guard items[i].status == .completed, let oldName = items[i].savedFileName else {
            throw DownloadRenameError.notCompleted
        }

        let fm = FileManager.default
        let source = Self.downloadsDir.appendingPathComponent(oldName)
        guard fm.fileExists(atPath: source.path) else { throw DownloadRenameError.fileMissing }

        let trimmedName = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw DownloadRenameError.emptyName }
        guard !trimmedName.hasPrefix(".") else { throw DownloadRenameError.leadingDot }

        let invalidCharacters = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        guard trimmedName.unicodeScalars.allSatisfy({ !invalidCharacters.contains($0) }) else {
            throw DownloadRenameError.invalidCharacters
        }

        let fileExtension = (oldName as NSString).pathExtension
        let baseName: String
        if !fileExtension.isEmpty, !(trimmedName as NSString).pathExtension.isEmpty {
            baseName = (trimmedName as NSString).deletingPathExtension
        } else {
            baseName = trimmedName
        }
        guard !baseName.isEmpty else { throw DownloadRenameError.emptyName }
        let destinationName = fileExtension.isEmpty ? baseName : "\(baseName).\(fileExtension)"
        guard destinationName.utf8.count <= 255 else { throw DownloadRenameError.filenameTooLong }
        guard destinationName != oldName else { return }

        let destination = Self.downloadsDir.appendingPathComponent(destinationName)
        guard !fm.fileExists(atPath: destination.path),
              !items.contains(where: {
                  $0.id != id && $0.status == .completed && $0.savedFileName == destinationName
              }) else {
            throw DownloadRenameError.duplicateName
        }

        do {
            try fm.moveItem(at: source, to: destination)
        } catch {
            throw DownloadRenameError.moveFailed(error.localizedDescription)
        }

        let oldRenamedFileName = items[i].renamedFileName
        items[i].savedFileName = destinationName
        items[i].renamedFileName = destinationName

        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: Self.indexURL, options: .atomic)
        } catch {
            let persistenceReason = error.localizedDescription
            items[i].savedFileName = oldName
            items[i].renamedFileName = oldRenamedFileName
            do {
                try fm.moveItem(at: destination, to: source)
            } catch {
                throw DownloadRenameError.rollbackFailed(
                    persistence: persistenceReason,
                    rollback: error.localizedDescription
                )
            }
            throw DownloadRenameError.persistenceFailed(persistenceReason)
        }

        PlaybackPositionStore.migrate(from: oldName, to: destinationName)
        showToast("Renamed to \(destinationName)")
    }

    func receivedBytes(_ item: DownloadItem) -> Int64 {
        if item.status == .completed { return item.savedBytes }
        if let live = received[item.id] { return live }
        var total: Int64 = 0
        for part in item.parts where part.done { total += part.bytes }
        return total
    }

    func fraction(_ item: DownloadItem) -> Double? {
        if item.status == .completed { return 1 }
        guard item.totalBytes > 0 else { return nil }
        return min(1, Double(receivedBytes(item)) / Double(item.totalBytes))
    }

    /// One short line for paused / failed rows that says what Resume / Retry will do. nil = nothing to add.
    func resumeNote(_ item: DownloadItem) -> String? {
        guard item.status == .paused || item.status == .failed else { return nil }
        if item.isWeb == true {
            if item.isHLS { return "Start it again from the video list on the page" }
            if webHandler.canRestart(item.id) {
                return item.status == .paused
                    ? "Resume restarts from the beginning. Interrupted bytes cannot be continued."
                    : "Retry restarts from the beginning. Interrupted bytes cannot be continued."
            }
            if webHandler.hasSession(item.id) {
                return "This request cannot be safely repeated. Start the download again from the page."
            }
            return "Page session is gone: Retry starts a new request from the beginning"
        }
        if item.note == Self.pausedTaskNote {
            return "Resume continues the paused transfer; unavailable parts may restart"
        }
        let unfinished = item.parts.filter { !$0.done }
        guard !unfinished.isEmpty else { return nil }
        let fm = FileManager.default
        let withResume = unfinished.filter { fm.fileExists(atPath: Self.resumeURL(item.id, $0.index).path) }.count
        let finishedParts = item.parts.count - unfinished.count
        if withResume == unfinished.count { return "Resume ready: continues where it stopped" }
        if withResume > 0 || finishedParts > 0 { return "Finished parts are kept, the rest restarts from its beginning" }
        return "Restarts from the beginning"
    }

    func showToast(_ text: String) {
        toast = text
        toastWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.toast = nil }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }

    // MARK: WebKit (page-click) downloads - called by WebDownloadHandler on the main thread

    /// `isHLS` marks a stream row created by `HLSDownloader`; such a row is never handled by the file engine.
    func webBegin(url: URL?, isHLS: Bool = false) -> UUID {
        let name = Self.sanitize(url?.lastPathComponent ?? "download")
        let target = url ?? URL(string: "about:blank")!
        var item = DownloadItem(url: target, fileName: name, nameFromServer: false, headers: [:])
        item.status = .downloading
        item.isWeb = true
        if isHLS { item.hls = true }
        items.insert(item, at: 0)
        persist()
        showToast("Download started: \(name)")
        return item.id
    }

    func webNamed(_ id: UUID, name: String, mime: String?, total: Int64) {
        guard let i = index(of: id) else { return }
        items[i].fileName = Self.withExtension(Self.sanitize(name), mime: mime)
        items[i].mimeType = mime
        items[i].totalBytes = total
        persist()
    }

    func webProgress(_ id: UUID, bytes: Int64) {
        guard index(of: id) != nil else { return }
        // Always store the latest byte count before throttling UI publication. Otherwise
        // the first resumed progress callback can be dropped and leave the row at Zero KB.
        received[id] = bytes
        if bytes > 0, let i = index(of: id), items[i].note == Self.webRestartingNote {
            items[i].note = "Restarted from zero. Interrupted bytes were not continued."
            persist()
        }
        let now = Date()
        if let last = lastPublish[id], now.timeIntervalSince(last) < 0.25 { return }
        lastPublish[id] = now
    }

    func webFinished(_ id: UUID, file: URL?, expected: Int64) {
        let fm = FileManager.default
        guard let i = index(of: id) else {
            if let file = file { try? fm.removeItem(at: file.deletingLastPathComponent()) }
            return
        }
        guard let file = file, let attrs = try? fm.attributesOfItem(atPath: file.path) else {
            webFailed(id, message: "The downloaded file could not be found")
            return
        }
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        if expected >= 0 && size != expected {
            try? fm.removeItem(at: file.deletingLastPathComponent())
            webFailed(id, message: "Incomplete data (\(size) of \(expected) bytes)")
            return
        }
        do {
            try fm.createDirectory(at: Self.downloadsDir, withIntermediateDirectories: true)
            let name = Self.uniqueName(items[i].fileName, in: Self.downloadsDir)
            try fm.moveItem(at: file, to: Self.downloadsDir.appendingPathComponent(name))
            try? fm.removeItem(at: file.deletingLastPathComponent())
            items[i].status = .completed
            items[i].savedFileName = name
            items[i].savedBytes = size
            items[i].errorMessage = nil
            received[id] = nil
            persist()
            showToast("Saved: \(name)")
        } catch {
            try? fm.removeItem(at: file.deletingLastPathComponent())
            webFailed(id, message: error.localizedDescription)
            return
        }
        pump()
    }

    func webResumeSaved(_ id: UUID, bytes: Int64) {
        guard let i = index(of: id) else { return }
        items[i].status = .paused
        items[i].errorMessage = nil
        items[i].note = nil
        received[id] = max(0, bytes)
        lastPublish[id] = nil
        persist()
        pump()
    }

    static let webRestartingNote = "Restarting from the beginning… Interrupted bytes cannot be continued."

    func webRestartingFromBeginning(_ id: UUID) {
        guard let i = index(of: id) else { return }
        items[i].status = .downloading
        items[i].errorMessage = nil
        items[i].note = Self.webRestartingNote
        received[id] = 0
        lastPublish[id] = nil
        persist()
    }

    /// Hands a browser GET over to the URLSession engine, which can resume at the interrupted byte.
    func webHandOff(_ id: UUID, url: URL, headers: [String: String], fileName: String, mime: String?,
                    probe: HTTPURLResponse) {
        guard let i = index(of: id), items[i].status == .downloading else { return }
        items[i].url = url
        items[i].headers = headers
        items[i].fileName = Self.withExtension(Self.sanitize(fileName), mime: mime)
        items[i].nameFromServer = true
        items[i].mimeType = mime
        items[i].isWeb = nil
        items[i].note = nil
        received[id] = nil
        // The verified probe is reused: no second request before the transfer starts.
        // The row already holds a running slot, so its parts start right away.
        applyProbe(probe, at: i)
        persist()
        launchPendingParts(id)
    }

    func webFailed(_ id: UUID, message: String) {
        guard let i = index(of: id) else { return }
        items[i].status = .failed
        items[i].errorMessage = message
        items[i].note = nil
        received[id] = nil
        persist()
        showToast("Download failed: \(items[i].fileName)")
        pump()
    }

    // MARK: Clipboard detection

    /// Call when the app becomes active. Reads the clipboard only when it changed since the last check
    /// (iOS shows its "Allow Paste" prompt on reads, so we keep reads rare). Can be disabled in Settings.
    func checkClipboard() {
        let enabled = UserDefaults.standard.object(forKey: Self.clipboardKey) as? Bool ?? true
        guard enabled else { return }
        let board = UIPasteboard.general
        guard board.changeCount != lastChangeCount else { return }
        lastChangeCount = board.changeCount
        guard board.hasURLs || board.hasStrings else { return }

        var found: URL?
        if let url = board.url {
            found = url
        } else if let text = board.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains(" "), !text.contains("\n") {
            found = URL(string: text)
        }
        guard let url = found,
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              Self.linkExtensions.contains(url.pathExtension.lowercased()) else { return }
        if items.contains(where: { $0.url == url && $0.status != .failed }) { return }
        clipboardCandidate = url
    }

    // MARK: Scheduling

    private func index(of id: UUID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    /// Starts queued items while fewer than `maxActive` are running (oldest first).
    private func pump() {
        var slots = Self.maxActive - items.filter { $0.status.isRunning }.count
        guard slots > 0 else { return }
        for item in items.reversed() where item.status == .queued {
            if slots <= 0 { break }
            slots -= 1
            startItem(item.id)
        }
    }

    private func startItem(_ id: UUID) {
        guard let i = index(of: id) else { return }

        // Safety net: an HLS row must never enter the file engine (it would only save the playlist text).
        if items[i].isHLS {
            items[i].status = .failed
            items[i].errorMessage = "Start this stream again from the video list on the page."
            persist()
            return
        }

        // Parts already planned (resume after pause / failure / relaunch): no new probe needed.
        if !items[i].parts.isEmpty {
            items[i].status = .downloading
            items[i].errorMessage = nil
            items[i].note = nil
            persist()
            resumeSuspendedTasks(for: id)
            return
        }

        items[i].status = .probing
        items[i].errorMessage = nil
        persist()
        let request = makeRequest(url: items[i].url, headers: items[i].headers, range: "bytes=0-0", timeout: 25)
        Task {
            let response = await LinkProber().run(request)
            await MainActor.run { self.finishProbe(id, response) }
        }
    }

    private func finishProbe(_ id: UUID, _ response: HTTPURLResponse?) {
        guard let i = index(of: id), items[i].status == .probing else { return }
        applyProbe(response, at: i)
        items[i].status = .downloading
        persist()
        launchPendingParts(id)
    }

    private func applyProbe(_ response: HTTPURLResponse?, at i: Int) {
        var size: Int64 = -1
        var ranged = false
        if let r = response {
            let encoding = (r.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
            let plain = encoding.isEmpty || encoding == "identity"
            if r.statusCode == 206, plain,
               let header = r.value(forHTTPHeaderField: "Content-Range"),
               let totalText = header.split(separator: "/").last,
               let total = Int64(totalText), total > 0 {
                size = total
                ranged = true
            } else if r.statusCode == 200, plain, r.expectedContentLength > 0 {
                size = r.expectedContentLength
            }
            items[i].rangeValidator = nil
            items[i].rangeValidatorHeader = nil
            if let etag = r.value(forHTTPHeaderField: "ETag"), !etag.lowercased().hasPrefix("w/") {
                items[i].rangeValidator = etag
                items[i].rangeValidatorHeader = "ETag"
            } else if let lastModified = r.value(forHTTPHeaderField: "Last-Modified") {
                items[i].rangeValidator = lastModified
                items[i].rangeValidatorHeader = "Last-Modified"
            }
            if let mime = r.mimeType { items[i].mimeType = mime }
            if !items[i].nameFromServer, let suggested = r.suggestedFilename,
               !suggested.isEmpty, suggested != "Unknown" {
                items[i].fileName = Self.sanitize(suggested)
            }
        }
        items[i].fileName = Self.withExtension(items[i].fileName, mime: items[i].mimeType)
        items[i].totalBytes = size

        var parts: [DownloadPart] = []
        if ranged && size >= Self.minPartedSize {
            let count = size >= Self.bigFileSize ? Self.maxParts : 2
            let chunk = (size + Int64(count) - 1) / Int64(count)
            for n in 0..<count {
                let start = Int64(n) * chunk
                let end = min(size - 1, start + chunk - 1)
                if start > end { break }
                parts.append(DownloadPart(index: n, start: start, end: end))
            }
            items[i].ranged = true
        } else {
            // Single stream. If the size is known it is still verified after the download.
            parts.append(DownloadPart(index: 0, start: 0, end: size > 0 ? size - 1 : -1))
            items[i].ranged = false
        }
        items[i].parts = parts
    }

    private func makeRequest(url: URL, headers: [String: String], range: String?, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        if request.value(forHTTPHeaderField: "User-Agent") == nil {
            request.setValue(Self.fallbackUA, forHTTPHeaderField: "User-Agent")
        }
        // No compression: the byte count on disk must equal Content-Length / Content-Range.
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if let range = range { request.setValue(range, forHTTPHeaderField: "Range") }
        return request
    }

    // MARK: Parts

    /// Starts every unfinished part that has no running task; merges when everything is done.
    private func launchPendingParts(_ id: UUID) {
        guard let i = index(of: id), items[i].status == .downloading else { return }
        validateParts(at: i)
        let item = items[i]
        if item.parts.isEmpty { return }
        if item.parts.allSatisfy({ $0.done }) {
            startMerge(id)
            return
        }
        for part in item.parts where !part.done {
            startPart(item, part)
        }
    }

    /// A part marked done must still exist on disk and match its recorded byte count.
    /// This prevents a truncated or replaced part from being treated as complete after relaunch.
    private func validateParts(at i: Int) {
        let fm = FileManager.default
        var changed = false
        for p in items[i].parts.indices where items[i].parts[p].done {
            let part = items[i].parts[p]
            let url = Self.partURL(items[i].id, part.index)
            let attributes = try? fm.attributesOfItem(atPath: url.path)
            let actual = (attributes?[.size] as? NSNumber)?.int64Value
            let expected = part.expectedLength
            let isValid = actual.map { $0 == part.bytes && (expected < 0 || $0 == expected) } ?? false
            if !isValid {
                try? fm.removeItem(at: url)
                try? fm.removeItem(at: Self.resumeURL(items[i].id, part.index))
                items[i].parts[p].done = false
                items[i].parts[p].bytes = 0
                changed = true
            }
        }
        if changed { persist() }
    }

    /// Resume data is a binary plist with NSURLSessionResume* keys. A background session raises an exception on
    /// garbage, so anything that does not look right is thrown away instead of being handed to URLSession.
    private static func isPlausibleResumeData(_ data: Data) -> Bool {
        guard data.count > 32,
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else { return false }
        return dict.keys.contains { $0.hasPrefix("NSURLSessionResume") }
    }

    private func startPart(_ item: DownloadItem, _ part: DownloadPart) {
        // Each task gets a unique identity. A cancelled task's late callback must never
        // clear the live marker belonging to its replacement for the same part.
        let partPrefix = "\(item.id.uuidString)#\(part.index)"
        guard !live.contains(where: { $0 == partPrefix || $0.hasPrefix(partPrefix + "#") }) else { return }
        let key = partPrefix + "#" + UUID().uuidString

        let task: URLSessionDownloadTask
        let resume = Self.resumeURL(item.id, part.index)
        if let data = try? Data(contentsOf: resume), Self.isPlausibleResumeData(data) {
            // The file stays on disk until the part finishes (or the server refuses it), so a crash or a
            // network error right now does not lose the partial data.
            task = session.downloadTask(withResumeData: data)
            resumedKeys.insert(key)
        } else {
            try? FileManager.default.removeItem(at: resume)
            let range: String? = item.ranged ? "bytes=\(part.start)-\(part.end)" : nil
            var request = makeRequest(url: item.url, headers: item.headers, range: range, timeout: 60)
            if item.ranged, let validator = item.rangeValidator {
                request.setValue(validator, forHTTPHeaderField: "If-Range")
            }
            task = session.downloadTask(with: request)
        }
        task.taskDescription = key
        live.insert(key)
        liveBytes[key] = 0
        task.resume()
    }

    /// Temporarily suspends the background tasks without discarding their daemon-managed partial files.
    private func suspendTasks(for id: UUID) {
        let prefix = id.uuidString + "#"
        session.getAllTasks { [weak self] tasks in
            guard let self = self else { return }
            DispatchQueue.main.async {
                // The row may have been removed or otherwise changed while getAllTasks was pending.
                // Never suspend tasks for an item that is no longer in the paused transition.
                guard let i = self.index(of: id),
                      self.items[i].status == .paused else {
                    self.pendingSuspensions.remove(id)
                    return
                }
                for task in tasks {
                    guard let description = task.taskDescription,
                          description.hasPrefix(prefix),
                          task.state == .running else { continue }
                    task.suspend()
                }
                self.pendingSuspensions.remove(id)
            }
        }
    }

    /// Resumes the existing suspended tasks. If iOS no longer has a task for an unfinished part,
    /// remove its stale live marker so launchPendingParts can safely recreate that part.
    private func resumeSuspendedTasks(for id: UUID) {
        let prefix = id.uuidString + "#"
        session.getAllTasks { [weak self] tasks in
            guard let self = self else { return }
            DispatchQueue.main.async {
                // Pause / Remove may have happened while the asynchronous task snapshot was pending.
                // Recheck the row before resuming anything from that stale snapshot.
                guard let i = self.index(of: id), self.items[i].status == .downloading else { return }
                var foundParts = Set<Int>()
                for task in tasks {
                    guard let key = task.taskDescription,
                          key.hasPrefix(prefix),
                          let parsed = Self.parseKey(key), parsed.0 == id,
                          let part = self.items[i].parts.first(where: { $0.index == parsed.1 }),
                          !part.done else { continue }
                    // Keep completed tasks in the snapshot until their queued delegate callback
                    // commits the temporary file; starting a replacement too early could duplicate a part.
                    if task.state == .canceling { continue }
                    foundParts.insert(parsed.1)
                    if task.state == .suspended { task.resume() }
                }
                let item = self.items[i]
                for part in item.parts where !part.done && !foundParts.contains(part.index) {
                    let partPrefix = "\(id.uuidString)#\(part.index)#"
                    self.live = Set(self.live.filter { !$0.hasPrefix(partPrefix) })
                    self.liveBytes = self.liveBytes.filter { !$0.key.hasPrefix(partPrefix) }
                    self.startPart(item, part)
                }
                if item.parts.allSatisfy({ $0.done }) {
                    self.startMerge(id)
                }
            }
        }
    }

    private func cancelTasks(for id: UUID) {
        let prefix = id.uuidString + "#"
        // Capture the exact task identities before the asynchronous URLSession snapshot.
        // A fallback/retry can create a replacement task while getAllTasks is pending;
        // matching only the download UUID would then cancel that new task as well.
        let identitiesToCancel = Set(live.filter { $0.hasPrefix(prefix) })
        guard !identitiesToCancel.isEmpty else { return }
        session.getAllTasks { tasks in
            for task in tasks {
                guard let description = task.taskDescription,
                      identitiesToCancel.contains(description) else { continue }
                task.cancel()
            }
        }
    }

    private func retryPart(_ id: UUID, _ idx: Int, reason: String) {
        guard let i = index(of: id), items[i].status == .downloading,
              let p = items[i].parts.firstIndex(where: { $0.index == idx }) else { return }
        items[i].parts[p].retries += 1
        let retries = items[i].parts[p].retries
        if retries > Self.maxRetries {
            failItem(id, message: reason)
            return
        }
        persist()
        let delay = Double(retries) * 1.5
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.launchPendingParts(id)
        }
    }

    /// The saved resume data was refused (or did not match the file any more): drop it and fetch this part again
    /// from its beginning. No retry is counted; the row gets a note so the restart is not a surprise.
    private func restartWithoutResume(_ id: UUID, _ idx: Int) {
        try? FileManager.default.removeItem(at: Self.resumeURL(id, idx))
        guard let i = index(of: id), items[i].status == .downloading else { return }
        items[i].note = "The server did not accept resuming, so a part restarted from its beginning."
        persist()
        launchPendingParts(id)
    }

    private func failItem(_ id: UUID, message: String) {
        guard let i = index(of: id) else { return }
        items[i].status = .failed
        items[i].errorMessage = message
        persist()
        cancelTasks(for: id)
        showToast("Download failed: \(items[i].fileName)")
        pump()
    }

    /// The server ignored the Range header: throw away the split plan and fetch the file as one stream.
    private func fallBackToSingleStream(_ id: UUID,
                                        expectedSize: Int64? = nil,
                                        replaceExpectedSize: Bool = false) {
        guard let i = index(of: id) else { return }
        cancelTasks(for: id)
        let dir = Self.partsDir(id)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if replaceExpectedSize {
            if let expectedSize, expectedSize > 0 {
                items[i].totalBytes = expectedSize
            } else {
                items[i].totalBytes = -1
            }
        } else if let expectedSize, expectedSize > 0 {
            items[i].totalBytes = expectedSize
        }
        items[i].rangeValidator = nil
        items[i].rangeValidatorHeader = nil
        let size = items[i].totalBytes
        items[i].ranged = false
        items[i].parts = [DownloadPart(index: 0, start: 0, end: size > 0 ? size - 1 : -1)]
        persist()
        // If an old task for part 0 is still cancelling, partFailed(cancelled:) starts the new part 0 afterwards.
        launchPendingParts(id)
    }

    // MARK: Merge

    private enum MergeError: LocalizedError {
        case missingPart(Int)
        case sizeMismatch(expected: Int64, actual: Int64)

        var errorDescription: String? {
            switch self {
            case .missingPart(let index):
                return "Part \(index + 1) is missing on disk"
            case .sizeMismatch(let expected, let actual):
                return "File size mismatch (expected \(expected) bytes, got \(actual))"
            }
        }
    }

    private func startMerge(_ id: UUID) {
        guard !mergingIDs.contains(id), let i = index(of: id) else { return }
        mergingIDs.insert(id)
        items[i].status = .merging
        items[i].errorMessage = nil
        persist()
        let item = items[i]
        let background = UIApplication.shared.beginBackgroundTask(withName: "eyeloader.merge", expirationHandler: nil)
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try DownloadManager.merge(item) }
            DispatchQueue.main.async {
                self.mergeFinished(id, result)
                UIApplication.shared.endBackgroundTask(background)
            }
        }
    }

    /// Runs off the main thread. Returns (final file name, byte count). Safe to run again after a crash.
    private static func merge(_ item: DownloadItem) throws -> (String, Int64) {
        let fm = FileManager.default
        let parts = item.parts.sorted { $0.index < $1.index }
        for part in parts where !fm.fileExists(atPath: partURL(item.id, part.index).path) {
            throw MergeError.missingPart(part.index)
        }

        var total: Int64 = 0
        let source: URL
        let isTemp: Bool

        if parts.count == 1 {
            // Single part: no copy, the part file itself becomes the download.
            source = partURL(item.id, parts[0].index)
            let attrs = try fm.attributesOfItem(atPath: source.path)
            total = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            isTemp = false
        } else {
            let tmp = partsDir(item.id).appendingPathComponent("merged.tmp")
            try? fm.removeItem(at: tmp)
            fm.createFile(atPath: tmp.path, contents: nil)
            let out = try FileHandle(forWritingTo: tmp)
            do {
                for part in parts {
                    let input = try FileHandle(forReadingFrom: partURL(item.id, part.index))
                    defer { try? input.close() }
                    while true {
                        let chunk: Data? = try autoreleasepool { try input.read(upToCount: 1 << 20) }
                        guard let data = chunk, !data.isEmpty else { break }
                        try out.write(contentsOf: data)
                        total += Int64(data.count)
                    }
                }
                try out.close()
            } catch {
                try? out.close()
                try? fm.removeItem(at: tmp)
                throw error
            }
            source = tmp
            isTemp = true
        }

        if item.totalBytes >= 0 && total != item.totalBytes {
            if isTemp { try? fm.removeItem(at: source) }
            throw MergeError.sizeMismatch(expected: item.totalBytes, actual: total)
        }

        try fm.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        let name = uniqueName(item.fileName, in: downloadsDir)
        try fm.moveItem(at: source, to: downloadsDir.appendingPathComponent(name))
        return (name, total)
    }

    private func mergeFinished(_ id: UUID, _ result: Result<(String, Int64), Error>) {
        mergingIDs.remove(id)
        guard let i = index(of: id) else {
            // Item was removed while merging: do not leave an orphan file behind.
            if case .success(let value) = result {
                try? FileManager.default.removeItem(at: Self.downloadsDir.appendingPathComponent(value.0))
            }
            return
        }
        switch result {
        case .success(let value):
            items[i].status = .completed
            items[i].savedFileName = value.0
            items[i].savedBytes = value.1
            items[i].errorMessage = nil
            items[i].note = nil
            received[id] = nil
            persist()
            try? FileManager.default.removeItem(at: Self.partsDir(id))
            showToast("Saved: \(value.0)")
        case .failure(let error):
            // Data cannot be trusted: forget the parts so a retry downloads everything again.
            for p in items[i].parts.indices {
                items[i].parts[p].done = false
                items[i].parts[p].bytes = 0
                items[i].parts[p].retries = 0
            }
            items[i].status = .failed
            items[i].errorMessage = error.localizedDescription
            received[id] = nil
            persist()
            try? FileManager.default.removeItem(at: Self.partsDir(id))
            showToast("Download failed: \(items[i].fileName)")
        }
        pump()
    }

    // MARK: URLSessionDownloadDelegate (called on a background queue)

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let key = downloadTask.taskDescription, let parsed = Self.parseKey(key) else { return }
        DispatchQueue.main.async {
            self.progressUpdate(key: key, id: parsed.0, bytes: totalBytesWritten)
        }
    }

    /// The temp file is deleted when this method returns, so it is moved here, synchronously.
    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let key = downloadTask.taskDescription, let parsed = Self.parseKey(key) else { return }
        let id = parsed.0
        let idx = parsed.1
        let response = downloadTask.response as? HTTPURLResponse

        let fm = FileManager.default
        let dir = Self.partsDir(id)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        // Unique temp name: a duplicate delivery can never overwrite a finished part file.
        let temp = dir.appendingPathComponent("part-\(idx).\(UUID().uuidString).dl")
        var size: Int64 = -1
        do {
            try fm.moveItem(at: location, to: temp)
            let attrs = try fm.attributesOfItem(atPath: temp.path)
            size = (attrs[.size] as? NSNumber)?.int64Value ?? -1
        } catch {
            size = -1
        }
        DispatchQueue.main.async {
            self.partFinished(key: key, id: id, idx: idx, response: response, size: size, temp: temp)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error, let key = task.taskDescription, let parsed = Self.parseKey(key) else { return }
        let ns = error as NSError
        var hasResumeData = false
        if let data = ns.userInfo[NSURLSessionDownloadTaskResumeData] as? Data, !data.isEmpty {
            let dir = Self.partsDir(parsed.0)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // Written here (before partFailed runs on main) so the retry that follows picks it up.
            try? data.write(to: Self.resumeURL(parsed.0, parsed.1), options: .atomic)
            hasResumeData = true
        }
        let cancelled = ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled
        // Connection trouble says nothing about the resume data being bad.
        let transient = hasResumeData || Self.isConnectivityError(ns)
        let message = Self.friendlyMessage(ns)
        DispatchQueue.main.async {
            self.partFailed(key: key, id: parsed.0, idx: parsed.1, cancelled: cancelled, transient: transient, message: message)
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            let handler = self.backgroundCompletionHandler
            self.backgroundCompletionHandler = nil
            handler?()
        }
    }

    // MARK: Delegate results (main thread)

    private func progressUpdate(key: String, id: UUID, bytes: Int64) {
        guard live.contains(key) else { return }
        liveBytes[key] = bytes
        let now = Date()
        if let last = lastPublish[id], now.timeIntervalSince(last) < 0.25 { return }
        lastPublish[id] = now
        publishReceived(id)
    }

    private func publishReceived(_ id: UUID) {
        guard let i = index(of: id) else { return }
        var total: Int64 = 0
        for part in items[i].parts {
            if part.done {
                total += part.bytes
            } else {
                let prefix = "\(id.uuidString)#\(part.index)"
                total += liveBytes.reduce(Int64(0)) { partial, entry in
                    partial + ((entry.key == prefix || entry.key.hasPrefix(prefix + "#")) ? entry.value : 0)
                }
            }
        }
        received[id] = total
    }

    private func partFinished(key: String, id: UUID, idx: Int, response: HTTPURLResponse?, size: Int64, temp: URL) {
        let status = response?.statusCode ?? 0
        let fm = FileManager.default
        live.remove(key)
        liveBytes[key] = nil
        let wasResumed = resumedKeys.remove(key) != nil

        guard let i = index(of: id) else {
            try? fm.removeItem(at: temp)
            try? fm.removeItem(at: Self.partsDir(id))
            return
        }
        guard let p = items[i].parts.firstIndex(where: { $0.index == idx }) else {
            try? fm.removeItem(at: temp)
            return
        }
        if items[i].parts[p].done {
            // Duplicate delivery of a part we already have.
            try? fm.removeItem(at: temp)
            return
        }

        // A 206 response must describe the exact requested part. A matching byte count alone
        // is insufficient: a wrong range can produce a same-sized but corrupted merged file.
        if items[i].ranged && status == 206 {
            let expectedPart = items[i].parts[p]
            let parsedRange = response.flatMap(Self.parseContentRange)
            // If the probe supplied a validator, require the part response to echo the same
            // validator. If-Range alone is not enough when a server silently ignores it.
            let validatorMismatch: Bool
            if let header = items[i].rangeValidatorHeader,
               let expected = items[i].rangeValidator {
                validatorMismatch = response?.value(forHTTPHeaderField: header) != expected
            } else {
                validatorMismatch = false
            }
            let rangeMatches: Bool
            if let actual = parsedRange {
                let startMatches = wasResumed
                    ? actual.start >= expectedPart.start && actual.start <= expectedPart.end
                    : actual.start == expectedPart.start
                rangeMatches = startMatches
                    && actual.end == expectedPart.end
                    && actual.total == items[i].totalBytes
            } else {
                rangeMatches = false
            }
            if !rangeMatches || validatorMismatch {
                try? fm.removeItem(at: temp)
                if wasResumed {
                    restartWithoutResume(id, idx)
                } else {
                    fallBackToSingleStream(id, expectedSize: parsedRange?.total, replaceExpectedSize: true)
                }
                return
            }
        }

        // A 416 means the requested byte range is no longer satisfiable. A resumed task may
        // simply have stale resume state; a fresh 416 means the server's range behavior or
        // representation changed, so abandon the split plan and fetch one fresh full response.
        if items[i].ranged && status == 416 {
            try? fm.removeItem(at: temp)
            if wasResumed {
                restartWithoutResume(id, idx)
            } else {
                fallBackToSingleStream(
                    id,
                    expectedSize: response.flatMap(Self.parseUnsatisfiedContentRange),
                    replaceExpectedSize: true
                )
            }
            return
        }

        // Range ignored by the server: no split download possible.
        if items[i].ranged && status == 200 && !wasResumed {
            try? fm.removeItem(at: temp)
            let encoding = (response?.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased()
            let responseSize = response?.expectedContentLength ?? -1
            let newSize = (encoding.isEmpty || encoding == "identity") && responseSize > 0 ? responseSize : nil
            fallBackToSingleStream(id, expectedSize: newSize, replaceExpectedSize: true)
            return
        }

        // A full-file request never includes Range. A late callback from a cancelled
        // multipart task can still arrive after fallback changed the item to single-stream;
        // never accept that old 206 body as the complete file (especially when size is unknown).
        if !items[i].ranged && status == 206 {
            try? fm.removeItem(at: temp)
            retryPart(id, idx, reason: "Server returned partial content to a full-file request")
            return
        }

        let statusOK = items[i].ranged ? (status == 206) : (200...299).contains(status)
        guard statusOK, size >= 0 else {
            try? fm.removeItem(at: temp)
            // Expired / forbidden / gone link: retrying cannot help, say so clearly right away.
            if !statusOK, let message = Self.permanentHTTPMessage(status) {
                failItem(id, message: message)
                return
            }
            if wasResumed {
                restartWithoutResume(id, idx)
                return
            }
            retryPart(id, idx, reason: statusOK ? "Could not save the downloaded data" : "Server replied HTTP \(status)")
            return
        }

        let expected = items[i].parts[p].expectedLength
        if expected >= 0 && size != expected {
            try? fm.removeItem(at: temp)
            if wasResumed {
                restartWithoutResume(id, idx)
                return
            }
            retryPart(id, idx, reason: "Incomplete data (\(size) of \(expected) bytes)")
            return
        }

        let dest = Self.partURL(id, idx)
        try? fm.removeItem(at: dest)
        do {
            try fm.moveItem(at: temp, to: dest)
        } catch {
            try? fm.removeItem(at: temp)
            retryPart(id, idx, reason: "Could not store the part file")
            return
        }
        // The part is complete: its resume data is of no use any more.
        try? fm.removeItem(at: Self.resumeURL(id, idx))

        items[i].parts[p].done = true
        items[i].parts[p].bytes = size
        persist()
        publishReceived(id)

        if items[i].status == .downloading && items[i].parts.allSatisfy({ $0.done }) {
            startMerge(id)
        }
    }

    private func partFailed(key: String, id: UUID, idx: Int, cancelled: Bool, transient: Bool, message: String) {
        live.remove(key)
        liveBytes[key] = nil
        let wasResumed = resumedKeys.remove(key) != nil
        guard let i = index(of: id) else {
            try? FileManager.default.removeItem(at: Self.partsDir(id))
            return
        }
        // Paused / failed / removed items ignore late callbacks.
        guard items[i].status == .downloading else { return }
        if cancelled {
            // It was cancelled by cleanup or fallback: make sure unfinished parts are running.
            launchPendingParts(id)
        } else if wasResumed && !transient {
            // The resumed transfer died without new resume data and not because of the connection: the saved
            // resume data is stale or refused. Start this part over instead of failing the whole download.
            restartWithoutResume(id, idx)
        } else {
            retryPart(id, idx, reason: message)
        }
    }

    // MARK: Helpers

    /// Parses a concrete byte Content-Range such as "bytes 0-1048575/9000000".
    private static func parseContentRange(_ response: HTTPURLResponse) -> (start: Int64, end: Int64, total: Int64)? {
        guard let raw = response.value(forHTTPHeaderField: "Content-Range")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              raw.lowercased().hasPrefix("bytes ") else { return nil }
        let value = String(raw.dropFirst(6))
        let halves = value.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard halves.count == 2,
              let total = Int64(halves[1]), total > 0 else { return nil }
        let bounds = halves[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard bounds.count == 2,
              let start = Int64(bounds[0]),
              let end = Int64(bounds[1]),
              start >= 0, end >= start, end < total else { return nil }
        return (start, end, total)
    }

    /// Parses an unsatisfied range such as "bytes */12345" from HTTP 416.
    private static func parseUnsatisfiedContentRange(_ response: HTTPURLResponse) -> Int64? {
        guard let raw = response.value(forHTTPHeaderField: "Content-Range")?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              raw.lowercased().hasPrefix("bytes */") else { return nil }
        let total = String(raw.dropFirst(8))
        guard let value = Int64(total), value > 0 else { return nil }
        return value
    }

    private static func parseKey(_ key: String) -> (UUID, Int)? {
        let comps = key.split(separator: "#", maxSplits: 2)
        guard comps.count >= 2,
              let id = UUID(uuidString: String(comps[0])),
              let idx = Int(comps[1]) else { return nil }
        return (id, idx)
    }

    /// HTTP answers that will not change by trying again: the link is dead or needs a new sign-in.
    private static func permanentHTTPMessage(_ status: Int) -> String? {
        switch status {
        case 401, 403:
            return "The server refused this link (HTTP \(status)). It has probably expired or needs you to be signed in. Open the page again and start the download from there."
        case 404, 410:
            return "The file is gone or the link expired (HTTP \(status)). Open the page again to get a fresh link."
        default:
            return nil
        }
    }

    private static func isConnectivityError(_ error: NSError) -> Bool {
        guard error.domain == NSURLErrorDomain else { return false }
        switch error.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost,
             NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost, NSURLErrorDataNotAllowed,
             NSURLErrorDNSLookupFailed, NSURLErrorInternationalRoamingOff:
            return true
        default:
            return false
        }
    }

    private static func friendlyMessage(_ error: NSError) -> String {
        guard error.domain == NSURLErrorDomain else { return error.localizedDescription }
        switch error.code {
        case NSURLErrorNotConnectedToInternet:
            return "No internet connection."
        case NSURLErrorTimedOut:
            return "The connection timed out."
        case NSURLErrorNetworkConnectionLost:
            return "The connection was lost."
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
            return "Could not reach the server."
        case NSURLErrorDataNotAllowed:
            return "Mobile data is turned off for EyeLoader."
        default:
            return error.localizedDescription
        }
    }

    static func sanitize(_ name: String) -> String {
        var n = name.removingPercentEncoding ?? name
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        n = n.components(separatedBy: bad).joined(separator: "_")
        n = n.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        if n.isEmpty { n = "download" }
        if n.count > 120 {
            let ext = (n as NSString).pathExtension
            let base = String((n as NSString).deletingPathExtension.prefix(100))
            n = ext.isEmpty ? base : base + "." + ext
        }
        return n
    }

    private static func withExtension(_ name: String, mime: String?) -> String {
        guard (name as NSString).pathExtension.isEmpty,
              let mime = mime, mime != "application/octet-stream",
              let ext = UTType(mimeType: mime)?.preferredFilenameExtension else { return name }
        return name + "." + ext
    }

    private static func uniqueName(_ name: String, in dir: URL) -> String {
        let fm = FileManager.default
        if !fm.fileExists(atPath: dir.appendingPathComponent(name).path) { return name }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var n = 1
        while true {
            let candidate = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            if !fm.fileExists(atPath: dir.appendingPathComponent(candidate).path) { return candidate }
            n += 1
        }
    }

    /// Cookie header for `url` from the web view's cookie store (domain + secure match).
    static func cookieHeader(for url: URL, cookies: [HTTPCookie]) -> String? {
        guard !cookies.isEmpty, let host = url.host?.lowercased() else { return nil }
        let secure = url.scheme?.lowercased() == "https"
        let matching = cookies.filter { cookie in
            let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard host == domain || host.hasSuffix("." + domain) else { return false }
            return secure || !cookie.isSecure
        }
        guard !matching.isEmpty else { return nil }
        return HTTPCookie.requestHeaderFields(with: matching)["Cookie"]
    }
}

// MARK: - Link probe

/// Sends `GET` with `Range: bytes=0-0` and cancels as soon as the response headers arrive,
/// so nothing of the body is downloaded. Returns nil when the request fails.
final class LinkProber: NSObject, URLSessionDataDelegate {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<HTTPURLResponse?, Never>?
    private var session: URLSession?

    func run(_ request: URLRequest) async -> HTTPURLResponse? {
        await withCheckedContinuation { (cont: CheckedContinuation<HTTPURLResponse?, Never>) in
            lock.lock()
            continuation = cont
            let s = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
            session = s
            lock.unlock()
            s.dataTask(with: request).resume()
        }
    }

    private func finish(_ response: HTTPURLResponse?) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let s = session
        session = nil
        lock.unlock()
        cont?.resume(returning: response)
        s?.invalidateAndCancel()
    }

    func urlSession(_ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        finish(response as? HTTPURLResponse)
        completionHandler(.cancel)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(nil)
    }
}
