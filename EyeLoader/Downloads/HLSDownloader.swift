import Foundation
import UIKit
import CommonCrypto

/// Saves one HLS quality: downloads the segments (4 at a time), decrypts AES-128 ones, joins them into one file
/// (.ts, or .mp4 for fragmented-MP4 streams) and registers it in the normal Downloads list through the
/// DownloadManager web-download hooks, so progress, speed, ETA and the finished file look like any other download.
///
/// Limits: foreground work (iOS grants a short background extension), no live streams, no DRM / SAMPLE-AES.
enum HLSDownloader {
    enum HLSError: LocalizedError {
        case message(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .message(let text): return text
            case .cancelled: return "Cancelled"
            }
        }
    }

    private final class StopFlag {
        private let lock = NSLock()
        private var value = false
        func stop() { lock.lock(); value = true; lock.unlock() }
        var stopped: Bool { lock.lock(); defer { lock.unlock() }; return value }
    }

    private final class BackgroundTicket {
        var id = UIBackgroundTaskIdentifier.invalid
    }

    private static let fallbackUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    private static let parallel = 4

    static func start(_ item: DetectedMedia, context: MediaRequestContext) {
        // isHLS: the row is flagged as a stream from the start, so Retry / resume data of the file engine never apply to it.
        let id = DownloadManager.shared.webBegin(url: item.url, isHLS: true)
        let referer = item.pageURL ?? context.referer
        Task {
            await run(id: id, item: item, context: context, referer: referer)
        }
    }

    private static func run(id: UUID, item: DetectedMedia, context: MediaRequestContext, referer: URL?) async {
        let stop = StopFlag()
        let ticket = BackgroundTicket()
        await MainActor.run {
            ticket.id = UIApplication.shared.beginBackgroundTask(withName: "eyeloader.hls") {
                stop.stop()
                UIApplication.shared.endBackgroundTask(ticket.id)
                ticket.id = .invalid
            }
        }

        let result = await download(id: id, item: item, context: context, referer: referer, stop: stop)

        await MainActor.run {
            if ticket.id != .invalid {
                UIApplication.shared.endBackgroundTask(ticket.id)
                ticket.id = .invalid
            }
            switch result {
            case .success(let file):
                DownloadManager.shared.webFinished(id, file: file, expected: -1)
            case .failure(let error):
                if let hls = error as? HLSError, case .cancelled = hls { return }
                DownloadManager.shared.webFailed(id, message: error.localizedDescription + ". Start it again from the video list on the page.")
            }
        }
    }

    private static func download(id: UUID, item: DetectedMedia, context: MediaRequestContext,
                                 referer: URL?, stop: StopFlag) async -> Result<URL, Error> {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EyeLoaderWeb", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

            let listHeaders = context.headers(for: item.url, referer: referer)
            guard let text = await HLSPlaylist.fetchText(item.url, headers: listHeaders) else {
                throw HLSError.message("Could not read the stream playlist")
            }
            guard case .media(let media) = HLSPlaylist.parse(text, base: item.url) else {
                throw HLSError.message("This is a quality list, not a stream")
            }
            if media.isLive { throw HLSError.message("Live streams can't be saved") }
            if let why = media.unsupported { throw HLSError.message(why) }
            if media.segments.isEmpty { throw HLSError.message("The stream has no segments") }

            // Output name: fragmented MP4 -> .mp4, audio segments -> their own type, otherwise MPEG-TS.
            var ext = "ts"
            if media.initURL != nil {
                ext = item.isAudio ? "m4a" : "mp4"
            } else {
                let segExt = media.segments[0].url.pathExtension.lowercased()
                if ["aac", "mp3", "m4a"].contains(segExt) { ext = segExt }
            }
            let name = item.fileName(ext: ext)
            let total = media.segments.count

            var estimate: Int64 = -1
            if item.bandwidth > 0 && media.duration > 0 {
                estimate = Int64(Double(item.bandwidth) / 8.0 * media.duration)
            }
            let firstEstimate = estimate
            await MainActor.run {
                DownloadManager.shared.webNamed(id, name: name, mime: nil, total: firstEstimate)
            }

            // Decryption keys, fetched once.
            var fetchedKeys: [URL: Data] = [:]
            for keyURL in Set(media.segments.compactMap { $0.keyURL }) {
                let data = try await fetch(keyURL, range: nil, session: session,
                                           headers: context.headers(for: keyURL, referer: referer))
                guard data.count == 16 else { throw HLSError.message("The decryption key is invalid") }
                fetchedKeys[keyURL] = data
            }
            let keys = fetchedKeys

            let file = dir.appendingPathComponent(name)
            FileManager.default.createFile(atPath: file.path, contents: nil)
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }

            var written: Int64 = 0
            if let initURL = media.initURL {
                let data = try await fetch(initURL, range: nil, session: session,
                                           headers: context.headers(for: initURL, referer: referer))
                try handle.write(contentsOf: data)
                written += Int64(data.count)
            }

            var next = 0
            var lastPublish = Date.distantPast
            while next < total {
                if stop.stopped {
                    throw HLSError.message("Stopped when the app went to the background")
                }
                let alive = await MainActor.run {
                    DownloadManager.shared.items.first(where: { $0.id == id })?.status == .downloading
                }
                if !alive { throw HLSError.cancelled }

                let batch = Array(media.segments[next ..< min(next + parallel, total)])
                let chunks = try await withThrowingTaskGroup(of: (Int, Data).self) { group -> [Data] in
                    for (n, seg) in batch.enumerated() {
                        group.addTask {
                            let raw = try await HLSDownloader.fetch(seg.url, range: seg.range, session: session,
                                                                    headers: context.headers(for: seg.url, referer: referer))
                            return (n, try HLSDownloader.decryptIfNeeded(raw, seg, keys))
                        }
                    }
                    var ordered = [Data](repeating: Data(), count: batch.count)
                    for try await (n, data) in group { ordered[n] = data }
                    return ordered
                }
                for chunk in chunks {
                    try handle.write(contentsOf: chunk)
                    written += Int64(chunk.count)
                }
                next += batch.count

                let now = Date()
                if now.timeIntervalSince(lastPublish) > 0.8 || next >= total {
                    lastPublish = now
                    let bytes = written
                    let done = next
                    let projected = Int64(Double(bytes) / Double(done) * Double(total))
                    await MainActor.run {
                        DownloadManager.shared.webNamed(id, name: name, mime: nil, total: projected)
                        DownloadManager.shared.webProgress(id, bytes: bytes)
                    }
                }
            }
            return .success(file)
        } catch {
            try? FileManager.default.removeItem(at: dir)
            return .failure(error)
        }
    }

    // MARK: Network

    private static func fetch(_ url: URL, range: ClosedRange<Int64>?, session: URLSession,
                              headers: [String: String]) async throws -> Data {
        var lastError: Error = HLSError.message("Network error")
        for attempt in 0..<3 {
            if attempt > 0 { try? await Task.sleep(nanoseconds: 800_000_000) }
            var request = URLRequest(url: url, timeoutInterval: 30)
            for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
            if request.value(forHTTPHeaderField: "User-Agent") == nil {
                request.setValue(fallbackUA, forHTTPHeaderField: "User-Agent")
            }
            if let r = range {
                request.setValue("bytes=\(r.lowerBound)-\(r.upperBound)", forHTTPHeaderField: "Range")
            }
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw HLSError.message("No answer from the server")
                }
                guard (200...299).contains(http.statusCode) else {
                    throw HLSError.message("Server replied HTTP \(http.statusCode)")
                }
                if let r = range, http.statusCode == 200 {
                    // Server ignored the range: cut the wanted part out.
                    let lower = Int(r.lowerBound)
                    let upper = min(Int(r.upperBound) + 1, data.count)
                    guard lower < upper else { throw HLSError.message("Unexpected segment size") }
                    return data.subdata(in: lower..<upper)
                }
                return data
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: AES-128

    private static func decryptIfNeeded(_ data: Data, _ segment: HLSPlaylist.Segment, _ keys: [URL: Data]) throws -> Data {
        guard let keyURL = segment.keyURL, let key = keys[keyURL] else { return data }
        var iv = segment.iv ?? Data()
        if iv.count != 16 {
            // No explicit IV: the segment's sequence number (big endian) is the IV.
            let sequence = UInt64(segment.sequence).bigEndian
            iv = Data(repeating: 0, count: 8)
            withUnsafeBytes(of: sequence) { iv.append(contentsOf: $0) }
        }
        guard let plain = aesDecrypt(data, key: key, iv: iv) else {
            throw HLSError.message("Could not decrypt a segment")
        }
        return plain
    }

    private static func aesDecrypt(_ data: Data, key: Data, iv: Data) -> Data? {
        if data.isEmpty { return Data() }
        var out = Data(count: data.count + kCCBlockSizeAES128)
        let capacity = out.count
        var moved = 0
        let status: CCCryptorStatus = out.withUnsafeMutableBytes { outPtr in
            data.withUnsafeBytes { inPtr in
                key.withUnsafeBytes { keyPtr in
                    iv.withUnsafeBytes { ivPtr in
                        CCCrypt(CCOperation(kCCDecrypt),
                                CCAlgorithm(kCCAlgorithmAES),
                                CCOptions(kCCOptionPKCS7Padding),
                                keyPtr.baseAddress, key.count,
                                ivPtr.baseAddress,
                                inPtr.baseAddress, data.count,
                                outPtr.baseAddress, capacity,
                                &moved)
                    }
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        out.removeSubrange(moved..<out.count)
        return out
    }
}
