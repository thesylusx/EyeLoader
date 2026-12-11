import Foundation

/// Minimal HLS (.m3u8) reader: master lists (qualities, separate audio) and media lists (segments, keys).
enum HLSPlaylist {
    struct Variant {
        var url: URL
        var bandwidth: Int
        var width: Int
        var height: Int
        var codecs: String
        var audioGroup: String?
    }

    struct AudioRendition {
        var url: URL
        var name: String
    }

    struct Segment {
        var url: URL
        var duration: Double
        var sequence: Int
        var keyURL: URL?
        var iv: Data?
        var range: ClosedRange<Int64>?
    }

    struct Media {
        var segments: [Segment]
        var initURL: URL?
        var duration: Double
        var isLive: Bool
        /// Reason the stream cannot be saved (DRM, unsupported layout), nil when it can.
        var unsupported: String?
    }

    enum Parsed {
        case master([Variant], [AudioRendition])
        case media(Media)
    }

    static func fetchText(_ url: URL, headers: [String: String]) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        guard let result = try? await URLSession.shared.data(for: request),
              let http = result.1 as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else { return nil }
        return String(data: result.0, encoding: .utf8) ?? String(data: result.0, encoding: .isoLatin1)
    }

    static func parse(_ text: String, base: URL) -> Parsed {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if lines.contains(where: { $0.hasPrefix("#EXT-X-STREAM-INF") }) {
            return parseMaster(lines, base: base)
        }
        return .media(parseMedia(lines, base: base))
    }

    // MARK: Master

    private static func parseMaster(_ lines: [String], base: URL) -> Parsed {
        var variants: [Variant] = []
        var audios: [AudioRendition] = []
        var pending: [String: String]?

        for line in lines {
            if let v = value(line, "#EXT-X-STREAM-INF:") {
                pending = attributes(v)
            } else if let v = value(line, "#EXT-X-MEDIA:") {
                let a = attributes(v)
                if (a["TYPE"] ?? "").uppercased() == "AUDIO",
                   let uri = a["URI"], let url = resolve(uri, base) {
                    audios.append(AudioRendition(url: url, name: a["NAME"] ?? a["LANGUAGE"] ?? "Audio"))
                }
            } else if !line.hasPrefix("#"), let attrs = pending {
                pending = nil
                guard let url = resolve(line, base) else { continue }
                var width = 0
                var height = 0
                if let res = attrs["RESOLUTION"] {
                    let parts = res.lowercased().split(separator: "x")
                    if parts.count == 2 {
                        width = Int(parts[0]) ?? 0
                        height = Int(parts[1]) ?? 0
                    }
                }
                let bandwidth = Int(attrs["AVERAGE-BANDWIDTH"] ?? "") ?? Int(attrs["BANDWIDTH"] ?? "") ?? 0
                variants.append(Variant(url: url, bandwidth: bandwidth, width: width, height: height,
                                        codecs: attrs["CODECS"] ?? "", audioGroup: attrs["AUDIO"]))
            }
        }
        return .master(variants, audios)
    }

    // MARK: Media

    private static func parseMedia(_ lines: [String], base: URL) -> Media {
        var segments: [Segment] = []
        var sequence = 0
        var keyURL: URL?
        var iv: Data?
        var initURL: URL?
        var unsupported: String?
        var pendingDuration: Double?
        var pendingRange: (length: Int64, offset: Int64?)?
        var lastRangeEnd: Int64 = 0
        var ended = false
        var total = 0.0

        for line in lines {
            if let v = value(line, "#EXT-X-MEDIA-SEQUENCE:") {
                sequence = Int(v.trimmingCharacters(in: .whitespaces)) ?? 0
            } else if let v = value(line, "#EXT-X-KEY:") {
                let a = attributes(v)
                let method = (a["METHOD"] ?? "NONE").uppercased()
                if method == "NONE" {
                    keyURL = nil
                    iv = nil
                } else if method == "AES-128" {
                    if let uri = a["URI"], let url = resolve(uri, base) {
                        keyURL = url
                    } else {
                        unsupported = "The decryption key address is missing"
                    }
                    iv = a["IV"].flatMap { hexData($0) }
                } else {
                    unsupported = "Protected stream (\(method)) can't be saved"
                }
            } else if let v = value(line, "#EXT-X-MAP:") {
                let a = attributes(v)
                if a["BYTERANGE"] != nil {
                    unsupported = "This stream layout is not supported"
                }
                if let uri = a["URI"] { initURL = resolve(uri, base) }
            } else if let v = value(line, "#EXTINF:") {
                let first = v.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
                pendingDuration = Double(first.trimmingCharacters(in: .whitespaces))
            } else if let v = value(line, "#EXT-X-BYTERANGE:") {
                let parts = v.split(separator: "@")
                if let length = Int64(parts.first ?? ""), length > 0 {
                    pendingRange = (length, parts.count > 1 ? Int64(parts[1]) : nil)
                } else {
                    unsupported = "This stream layout is not supported"
                }
            } else if line.hasPrefix("#EXT-X-ENDLIST") {
                ended = true
            } else if !line.hasPrefix("#") {
                guard let duration = pendingDuration, let url = resolve(line, base) else { continue }
                var range: ClosedRange<Int64>?
                if let r = pendingRange {
                    let start = r.offset ?? lastRangeEnd
                    range = start...(start + r.length - 1)
                    lastRangeEnd = start + r.length
                }
                segments.append(Segment(url: url, duration: duration, sequence: sequence + segments.count,
                                        keyURL: keyURL, iv: iv, range: range))
                total += duration
                pendingDuration = nil
                pendingRange = nil
            }
        }
        return Media(segments: segments, initURL: initURL, duration: total, isLive: !ended, unsupported: unsupported)
    }

    // MARK: Helpers

    private static func value(_ line: String, _ prefix: String) -> String? {
        line.hasPrefix(prefix) ? String(line.dropFirst(prefix.count)) : nil
    }

    private static func resolve(_ text: String, _ base: URL) -> URL? {
        URL(string: text, relativeTo: base)?.absoluteURL
    }

    /// KEY=VALUE,KEY="VALUE, with comma"
    static func attributes(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        var key = ""
        var value = ""
        var inKey = true
        var inQuote = false
        for ch in text {
            if inKey {
                if ch == "=" { inKey = false } else { key.append(ch) }
            } else if ch == "\"" {
                inQuote.toggle()
            } else if ch == "," && !inQuote {
                result[key.trimmingCharacters(in: .whitespaces)] = value
                key = ""
                value = ""
                inKey = true
            } else {
                value.append(ch)
            }
        }
        if !key.isEmpty { result[key.trimmingCharacters(in: .whitespaces)] = value }
        return result
    }

    /// "0x1234..." -> 16 bytes (left padded)
    private static func hexData(_ text: String) -> Data? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.lowercased().hasPrefix("0x") { t = String(t.dropFirst(2)) }
        if t.count % 2 == 1 { t = "0" + t }
        var bytes: [UInt8] = []
        var idx = t.startIndex
        while idx < t.endIndex {
            let next = t.index(idx, offsetBy: 2)
            guard let b = UInt8(t[idx..<next], radix: 16) else { return nil }
            bytes.append(b)
            idx = next
        }
        if bytes.count < 16 { bytes = [UInt8](repeating: 0, count: 16 - bytes.count) + bytes }
        return Data(bytes)
    }
}
