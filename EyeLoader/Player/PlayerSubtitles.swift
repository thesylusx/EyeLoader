import SwiftUI

// External subtitle foundation for the NovaSurf player (SRT + WebVTT files).
//
// Self-contained and not wired into the player yet: the parser works on text / data, the controller answers
// "which cue is active at this time" (with an adjustable delay) and the overlay draws that cue. A later change
// connects it to `MediaPlayerView` (`controller.update(time: model.current)`). It does not touch AVPlayer, the
// playback model or the page: it only handles subtitle files that are handed to it. Subtitles from websites are
// not covered here.

// MARK: - Cue model

struct NovaSubtitleCue: Equatable, Identifiable {
    /// Position in the sorted cue list.
    let id: Int
    /// Seconds.
    let start: Double
    let end: Double
    /// Cleaned text, lines joined by "\n".
    let text: String
}

enum NovaSubtitleFormat: Equatable {
    case srt
    case webVTT
    case unknown
}

enum NovaSubtitleLoadError: Error, Equatable {
    case emptyFile
    case tooLarge
    case unreadableEncoding
    case noCuesFound

    var message: String {
        switch self {
        case .emptyFile: return "The subtitle file is empty."
        case .tooLarge: return "The subtitle file is too large."
        case .unreadableEncoding: return "The subtitle file could not be read."
        case .noCuesFound: return "No subtitles were found in this file."
        }
    }
}

struct NovaSubtitleParseResult: Equatable {
    var cues: [NovaSubtitleCue]
    var format: NovaSubtitleFormat
    /// Blocks that looked like cues but were malformed (bad time, empty text) and were left out.
    var skippedBlocks: Int
}

// MARK: - Parser

enum NovaSubtitleParser {
    /// Subtitle files are small; anything bigger is not a subtitle file.
    static let maxInputBytes = 5_000_000

    private struct RawCue {
        var start: Double
        var end: Double
        var text: String
    }

    // MARK: Entry points

    /// Decodes and parses file data. Safe on empty or garbage input (returns a failure, never crashes).
    static func parse(data: Data) -> Result<NovaSubtitleParseResult, NovaSubtitleLoadError> {
        guard !data.isEmpty else { return .failure(.emptyFile) }
        guard data.count <= maxInputBytes else { return .failure(.tooLarge) }
        guard let text = decode(data) else { return .failure(.unreadableEncoding) }
        let parsed = parse(text: text)
        return parsed.cues.isEmpty ? .failure(.noCuesFound) : .success(parsed)
    }

    /// Parses SRT or WebVTT text. Malformed blocks are skipped and counted.
    static func parse(text raw: String) -> NovaSubtitleParseResult {
        var text = raw
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = text.components(separatedBy: "\n")

        let firstLine = lines.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }?
            .trimmingCharacters(in: .whitespaces)
        let isVTT = firstLine?.hasPrefix("WEBVTT") == true

        // Blocks are separated by blank (or whitespace-only) lines.
        var blocks: [[String]] = []
        var current: [String] = []
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty {
                    blocks.append(current)
                    current = []
                }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { blocks.append(current) }

        var raws: [RawCue] = []
        var skipped = 0
        var isFirstBlock = true

        for var block in blocks {
            defer { isFirstBlock = false }
            let head = block[0].trimmingCharacters(in: .whitespaces)

            if isVTT && isFirstBlock && head.hasPrefix("WEBVTT") {
                // Header block (metadata lines are ignored). A file without the blank line after the header
                // still works: parsing continues from the first timing line.
                guard let arrow = block.firstIndex(where: { $0.contains("-->") }) else { continue }
                block = Array(block[arrow...])
            } else if isVTT && isNonCueBlock(head) {
                continue
            }

            let timingLines = block.indices.filter { block[$0].contains("-->") }
            guard !timingLines.isEmpty else {
                skipped += 1
                continue
            }

            for (k, timingIndex) in timingLines.enumerated() {
                var stop = block.count
                if k + 1 < timingLines.count {
                    stop = timingLines[k + 1]
                    // A bare number right before the next timing line is that cue's SRT index, not text.
                    if stop - 1 > timingIndex, isIndexLine(block[stop - 1]) { stop -= 1 }
                }
                guard let times = parseTiming(block[timingIndex]) else {
                    skipped += 1
                    continue
                }
                let body = block[(timingIndex + 1)..<stop]
                    .map { cleanText($0) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
                guard !body.isEmpty else {
                    skipped += 1
                    continue
                }
                raws.append(RawCue(start: times.start, end: times.end, text: body))
            }
        }

        // Sort by start time; equal starts keep the file order.
        let ordered = raws.enumerated()
            .sorted { a, b in
                a.element.start != b.element.start ? a.element.start < b.element.start : a.offset < b.offset
            }
            .map { $0.element }
        let cues = ordered.enumerated().map { index, cue in
            NovaSubtitleCue(id: index, start: cue.start, end: cue.end, text: cue.text)
        }

        let format: NovaSubtitleFormat = isVTT ? .webVTT : (cues.isEmpty ? .unknown : .srt)
        return NovaSubtitleParseResult(cues: cues, format: format, skippedBlocks: skipped)
    }

    // MARK: Decoding

    /// UTF-8 (with or without BOM) and UTF-16 with BOM; legacy files fall back to Windows-1252 / Latin-1.
    static func decode(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(data: data.dropFirst(3), encoding: .utf8)
        }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
    }

    // MARK: Timing

    /// "00:01:02,500", "00:01:02.500", "01:02.500", "1:02:03.5" -> seconds. Returns nil for anything invalid
    /// (non-digits, minutes or seconds out of range, wrong number of fields).
    static func parseTimestamp(_ raw: String) -> Double? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty else { return nil }
        let parts = s.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3, let secondsField = parts.last else { return nil }

        let secondPieces = secondsField.split(separator: ".", omittingEmptySubsequences: false)
        guard secondPieces.count == 1 || secondPieces.count == 2,
              isDigits(secondPieces[0]), secondPieces[0].count <= 2,
              let wholeSeconds = Int(secondPieces[0]), wholeSeconds < 60 else { return nil }

        var fraction = 0.0
        if secondPieces.count == 2 {
            let digits = secondPieces[1]
            guard isDigits(digits), digits.count <= 9, let value = Double("0." + digits) else { return nil }
            fraction = value
        }

        var hours = 0
        var minutes = 0
        if parts.count == 3 {
            guard isDigits(parts[0]), parts[0].count <= 3, isDigits(parts[1]),
                  let h = Int(parts[0]), let m = Int(parts[1]), m < 60 else { return nil }
            hours = h
            minutes = m
        } else {
            guard isDigits(parts[0]), parts[0].count <= 3, let m = Int(parts[0]) else { return nil }
            minutes = m
        }
        return Double(hours * 3600 + minutes * 60 + wholeSeconds) + fraction
    }

    /// "start --> end [cue settings]" -> (start, end). End must be after start.
    private static func parseTiming(_ line: String) -> (start: Double, end: Double)? {
        guard let arrow = line.range(of: "-->") else { return nil }
        let left = String(line[..<arrow.lowerBound])
        let right = String(line[arrow.upperBound...])
        guard let start = parseTimestamp(left) else { return nil }
        // WebVTT cue settings ("align:start position:10%") follow the end time after a space.
        let endToken = right.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map(String.init) ?? ""
        guard let end = parseTimestamp(endToken), end > start else { return nil }
        return (start, end)
    }

    // MARK: Text cleanup

    private static let breakPattern = "<br\\s*/?>"
    private static let tagPattern = "</?[A-Za-z][^>]*>|<\\d{1,2}:\\d{2}(?::\\d{2})?[.,]\\d{1,3}>"
    private static let overridePattern = "\\{\\\\[^}]*\\}"

    /// Removes markup (<i>, <b>, <c.class>, <00:01.000>, {\an8}), decodes the common HTML entities and trims.
    static func cleanText(_ line: String) -> String {
        var s = line
        s = s.replacingOccurrences(of: breakPattern, with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: tagPattern, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: overridePattern, with: "", options: .regularExpression)
        s = decodeEntities(s)
        return s.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lrm;", with: "")
            .replacingOccurrences(of: "&rlm;", with: "")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    // MARK: Small helpers

    private static func isDigits(_ s: Substring) -> Bool {
        !s.isEmpty && s.allSatisfy { ("0"..."9").contains($0) }
    }

    private static func isIndexLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return !t.isEmpty && t.allSatisfy { ("0"..."9").contains($0) }
    }

    /// WebVTT blocks that carry no cue: NOTE, STYLE, REGION.
    private static func isNonCueBlock(_ head: String) -> Bool {
        for keyword in ["NOTE", "STYLE", "REGION"] {
            if head == keyword || head.hasPrefix(keyword + " ") || head.hasPrefix(keyword + "\t") { return true }
        }
        return false
    }
}

// MARK: - Timeline (fast active-cue lookup)

/// Sorted cues + binary search. The delay is NOT stored here: the caller looks up `time - delay`, so changing the
/// delay never rewrites the cue data.
struct NovaSubtitleTimeline {
    private(set) var cues: [NovaSubtitleCue]
    private let longestCue: Double

    init(cues: [NovaSubtitleCue] = []) {
        let sorted = cues.sorted { $0.start < $1.start }
        self.cues = sorted
        self.longestCue = sorted.map { $0.end - $0.start }.max() ?? 0
    }

    var isEmpty: Bool { cues.isEmpty }

    /// The cue showing at `time`. With overlapping cues the one that started last wins.
    /// A cue is visible from its start (inclusive) to its end (exclusive).
    func cue(at time: Double) -> NovaSubtitleCue? {
        guard !cues.isEmpty, time.isFinite else { return nil }
        // First cue that starts after `time`.
        var low = 0
        var high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].start <= time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        // Walk back over the cues that already started; stop once no earlier cue can still be showing.
        var index = low - 1
        while index >= 0 {
            let candidate = cues[index]
            if time < candidate.end { return candidate }
            if candidate.start + longestCue < time { break }
            index -= 1
        }
        return nil
    }
}

// MARK: - Controller

/// Holds one loaded subtitle file and the active cue. Main-thread object (it is observed by SwiftUI).
/// Integration: call `update(time:)` whenever the playback time changes (the player model publishes it every
/// 0.25 s), then show `NovaSubtitleOverlay(controller:)` above the video.
final class NovaSubtitleController: ObservableObject {
    /// Allowed delay range in seconds. Positive = subtitles appear later, negative = earlier.
    static let delayRange: ClosedRange<Double> = -120...120

    @Published private(set) var activeCue: NovaSubtitleCue?
    @Published private(set) var delay: Double = 0
    @Published private(set) var isEnabled = true
    @Published private(set) var sourceName: String?
    @Published private(set) var cueCount = 0
    @Published private(set) var format: NovaSubtitleFormat = .unknown
    @Published private(set) var skippedBlocks = 0
    @Published private(set) var lastError: NovaSubtitleLoadError?

    private var timeline = NovaSubtitleTimeline()
    private var lastTime: Double = 0

    var hasSubtitles: Bool { cueCount > 0 }

    /// "+0.5 s" / "-1.0 s" / "0 s"
    var delayText: String {
        delay == 0 ? "0 s" : String(format: "%+.1f s", delay)
    }

    // MARK: Loading

    /// Parses and activates a subtitle file. On failure the previously loaded subtitles stay as they were and
    /// `lastError` is set.
    @discardableResult
    func load(data: Data, name: String? = nil) -> Result<Int, NovaSubtitleLoadError> {
        apply(NovaSubtitleParser.parse(data: data), name: name)
    }

    /// Same as `load(data:name:)` but parses off the main thread (large files).
    func loadInBackground(data: Data, name: String? = nil) {
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome = NovaSubtitleParser.parse(data: data)
            await MainActor.run {
                _ = self?.apply(outcome, name: name)
            }
        }
    }

    /// Removes the loaded subtitles.
    func clear() {
        timeline = NovaSubtitleTimeline()
        cueCount = 0
        format = .unknown
        skippedBlocks = 0
        sourceName = nil
        delay = 0
        lastError = nil
        setActive(nil)
    }

    private func apply(_ outcome: Result<NovaSubtitleParseResult, NovaSubtitleLoadError>,
                       name: String?) -> Result<Int, NovaSubtitleLoadError> {
        switch outcome {
        case .failure(let error):
            lastError = error
            return .failure(error)
        case .success(let parsed):
            timeline = NovaSubtitleTimeline(cues: parsed.cues)
            cueCount = parsed.cues.count
            format = parsed.format
            skippedBlocks = parsed.skippedBlocks
            sourceName = name
            delay = 0
            isEnabled = true
            lastError = nil
            setActive(timeline.cue(at: lastTime))
            return .success(parsed.cues.count)
        }
    }

    // MARK: Display switch

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        refresh()
    }

    // MARK: Delay

    func setDelay(_ seconds: Double) {
        guard seconds.isFinite else { return }
        let clamped = min(max(seconds, Self.delayRange.lowerBound), Self.delayRange.upperBound)
        // Round to milliseconds so repeated +/-0.5 steps never drift.
        let rounded = (clamped * 1000).rounded() / 1000
        guard rounded != delay else { return }
        delay = rounded
        refresh()
    }

    func adjustDelay(by step: Double) {
        setDelay(delay + step)
    }

    func resetDelay() {
        setDelay(0)
    }

    // MARK: Playback time

    /// Call with the current playback time in seconds.
    func update(time: Double) {
        guard time.isFinite else { return }
        lastTime = time
        refresh()
    }

    private func refresh() {
        guard isEnabled, !timeline.isEmpty else {
            setActive(nil)
            return
        }
        setActive(timeline.cue(at: lastTime - delay))
    }

    /// Publishes only real changes, so the overlay does not redraw on every time tick.
    private func setActive(_ cue: NovaSubtitleCue?) {
        if cue != activeCue { activeCue = cue }
    }
}

// MARK: - Overlay

struct NovaSubtitleStyle: Equatable {
    enum Backdrop: Equatable {
        /// Transparent: readability comes from the outline.
        case none
        /// Rounded dark box behind the text.
        case box(opacity: Double)
    }

    var fontSize: CGFloat = 18
    var weight: Font.Weight = .semibold
    var textColor: Color = .white
    var backdrop: Backdrop = .none
    /// Dark outline + soft shadow around the letters (readable on bright and dark scenes without a box).
    var outline = true

    /// Transparent background with an outline (default).
    static let outlined = NovaSubtitleStyle()
    /// Semi-transparent dark box.
    static let boxed = NovaSubtitleStyle(backdrop: .box(opacity: 0.55), outline: false)
}

/// The text of one cue in the chosen style. Independent of the controller and of the player UI.
struct NovaSubtitleText: View {
    let text: String
    var style: NovaSubtitleStyle = .outlined

    private var hasBox: Bool {
        if case .box = style.backdrop { return true }
        return false
    }

    var body: some View {
        label
            .padding(.horizontal, hasBox ? 12 : 0)
            .padding(.vertical, hasBox ? 6 : 0)
            .background(boxBackground)
    }

    private var label: some View {
        let base = Text(text)
            .font(.system(size: style.fontSize, weight: style.weight))
            .foregroundColor(style.textColor)
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
        return Group {
            if style.outline {
                base
                    .shadow(color: Color.black.opacity(0.95), radius: 0, x: 1, y: 0)
                    .shadow(color: Color.black.opacity(0.95), radius: 0, x: -1, y: 0)
                    .shadow(color: Color.black.opacity(0.95), radius: 0, x: 0, y: 1)
                    .shadow(color: Color.black.opacity(0.95), radius: 0, x: 0, y: -1)
                    .shadow(color: Color.black.opacity(0.7), radius: 3, x: 0, y: 1)
            } else {
                base
            }
        }
    }

    @ViewBuilder
    private var boxBackground: some View {
        if case .box(let opacity) = style.backdrop {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(opacity))
        } else {
            Color.clear
        }
    }
}

/// Draws the active cue at the bottom of whatever it is placed over (fills its container, ignores touches).
/// `bottomPadding` lets the player lift the text while its controls are visible.
struct NovaSubtitleOverlay: View {
    @ObservedObject var controller: NovaSubtitleController
    var style: NovaSubtitleStyle = .outlined
    var bottomPadding: CGFloat = 28

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            if controller.isEnabled, let cue = controller.activeCue {
                NovaSubtitleText(text: cue.text, style: style)
                    .padding(.horizontal, 20)
                    .padding(.bottom, bottomPadding)
                    .id(cue.id)
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.15), value: controller.activeCue?.id)
        .animation(.easeInOut(duration: 0.25), value: bottomPadding)
    }
}
