import Foundation

// MARK: - Status

enum DownloadStatus: String, Codable {
    case queued, probing, downloading, paused, merging, completed, failed
}

extension DownloadStatus {
    /// Occupies one of the parallel download slots.
    var isRunning: Bool { self == .probing || self == .downloading || self == .merging }
    var canPause: Bool { self == .queued || self == .probing || self == .downloading }
    var canResume: Bool { self == .paused || self == .failed }
}

// MARK: - Model

/// One byte range of a file. Single-stream downloads have exactly one part.
struct DownloadPart: Codable, Equatable {
    var index: Int
    /// Inclusive byte range. end = -1 means the length is unknown.
    var start: Int64
    var end: Int64
    var done: Bool = false
    /// Size of the finished part file on disk.
    var bytes: Int64 = 0
    var retries: Int = 0

    var expectedLength: Int64 { end >= start ? end - start + 1 : -1 }
}

struct DownloadItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var url: URL
    var fileName: String
    /// true when the name came from the server (Content-Disposition / navigation response)
    var nameFromServer: Bool
    var mimeType: String?
    /// -1 = unknown. When known it is enforced as the final size (strict integrity).
    var totalBytes: Int64 = -1
    /// true = parts are fetched with Range requests; false = one plain GET
    var ranged: Bool = false
    /// Strong ETag or Last-Modified captured by the probe; used with If-Range for multipart consistency.
    var rangeValidator: String? = nil
    var rangeValidatorHeader: String? = nil
    var parts: [DownloadPart] = []
    var status: DownloadStatus = .queued
    var errorMessage: String?
    /// Referer / User-Agent / Cookie captured from the web view
    var headers: [String: String] = [:]
    var createdAt = Date()
    /// File name inside Documents/Downloads (never an absolute path: the container path changes on reinstall)
    var savedFileName: String?
    /// User-selected display name for a completed download. Optional for older persisted records.
    var renamedFileName: String? = nil
    var savedBytes: Int64 = 0
    /// true = handled by WebKit itself (WKDownload) inside the page's own session; optional so older
    /// items.json files (v0.3.0) still decode.
    var isWeb: Bool?
    /// Short info line shown under the row while it runs (for example "the server refused resuming, restarted").
    /// Optional so older items.json files still decode.
    var note: String?
    /// true = this row is an HLS stream saved by `HLSDownloader` (set when the row is created, so it does not depend
    /// on how the playlist URL looks). Optional so older items.json files still decode.
    var hls: Bool?
}

extension DownloadItem {
    /// An HLS stream saved by `HLSDownloader`: registered as a web download whose URL is the playlist. It cannot be
    /// retried through the file engine (that would only save the .m3u8 text), the video list on the page must be used.
    /// Rows created before the explicit flag existed are recognised by their .m3u8 playlist URL.
    var isHLS: Bool { isWeb == true && (hls == true || url.absoluteString.lowercased().contains(".m3u8")) }
}

// MARK: - Formatting helpers

enum DownloadFormat {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }

    static func icon(for fileName: String) -> String {
        switch (fileName as NSString).pathExtension.lowercased() {
        case "mp4", "m4v", "mov", "mkv", "webm", "avi", "flv", "3gp":
            return "film"
        case "mp3", "m4a", "aac", "flac", "wav", "ogg", "opus":
            return "music.note"
        case "jpg", "jpeg", "png", "gif", "webp", "heic":
            return "photo"
        case "zip", "rar", "7z", "tar", "gz":
            return "doc.zipper"
        case "pdf":
            return "doc.richtext"
        case "apk", "ipa", "dmg", "exe", "msi", "iso":
            return "shippingbox"
        default:
            return "doc"
        }
    }
}
