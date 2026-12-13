import Foundation
import Combine
import CryptoKit

/// One downloadable filter list (EasyList-style rules, a hosts file or a plain domain list).
struct AdFilterList: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let url: URL
    let defaultOn: Bool
    let isCustom: Bool
}

/// Turns the text of a filter list into plain blocking data (Foundation only, no WebKit).
/// Supported lines: `||domain^` (optionally `$third-party`), hosts lines (`0.0.0.0 domain`), plain / `*.domain`
/// lines, and generic hiding rules `##.class` / `###id`. Everything else (path rules, per-site rules, exceptions,
/// scriptlets, regex) is skipped on purpose, so a rule can only ever block a whole domain or hide a simple class / id.
enum AdFilterParser {
    struct Parsed {
        var domains: [String] = []
        var selectors: [String] = []
    }

    private static let ignoredHosts: Set<String> = ["localhost.localdomain", "broadcasthost"]

    static func parse(_ text: String) -> Parsed {
        var out = Parsed()
        var seenSelectors = Set<String>()
        for rawLine in text.split(whereSeparator: { $0.isNewline }) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let first = line.first else { continue }
            if first == "!" || first == "[" { continue }
            if line.hasPrefix("##") {
                let selector = String(line.dropFirst(2))
                if isSimpleSelector(selector), seenSelectors.insert(selector).inserted {
                    out.selectors.append(selector)
                }
                continue
            }
            if first == "#" || line.hasPrefix("@@") { continue }
            if line.contains("##") || line.contains("#@#") || line.contains("#?#")
                || line.contains("#$#") || line.contains("#%#") { continue }

            if line.hasPrefix("||") {
                var body = line.dropFirst(2)
                if let dollar = body.firstIndex(of: "$") {
                    let options = body[body.index(after: dollar)...]
                    body = body[..<dollar]
                    let allowed: Set<String> = ["third-party", "3p", "important"]
                    let names = options.split(separator: ",").map { String($0) }
                    if !names.allSatisfy({ allowed.contains($0) }) { continue }
                }
                let hostEnd = body.firstIndex(where: { "^/*:?|".contains($0) }) ?? body.endIndex
                let tail = body[hostEnd...]
                guard tail.isEmpty || tail == "^" || tail == "^|" else { continue }
                if let host = cleanHost(body[..<hostEnd]), !ignoredHosts.contains(host) {
                    out.domains.append(host)
                }
                continue
            }

            // hosts file or plain domain list
            var body = line
            if let hash = body.range(of: " #") { body = String(body[..<hash.lowerBound]) }
            let parts = body.split(whereSeparator: { $0 == " " || $0 == "\t" })
            let hostPart: Substring
            if parts.count == 1 {
                hostPart = parts[0]
            } else if parts.count >= 2, parts[0] == "0.0.0.0" || parts[0] == "127.0.0.1" {
                hostPart = parts[1]
            } else {
                continue
            }
            if let host = cleanHost(hostPart), !ignoredHosts.contains(host) { out.domains.append(host) }
        }
        return out
    }

    /// ".class" or "#id" with 3-60 safe characters; nothing else is ever used as a hiding selector.
    static func isSimpleSelector(_ s: String) -> Bool {
        guard let first = s.first, first == "." || first == "#" else { return false }
        guard s.count >= 4, s.count <= 61 else { return false }
        return s.dropFirst().allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// Lower-case host made only of letters, digits, dots and dashes, with at least one dot and one letter
    /// (so IP addresses are rejected). A leading "*." is removed.
    static func cleanHost(_ raw: Substring) -> String? {
        var s = raw.lowercased()
        while s.hasPrefix("*.") { s.removeFirst(2) }
        if s.hasPrefix(".") { s.removeFirst() }
        guard s.count >= 4, s.count <= 120, s.contains("."),
              !s.hasPrefix("-"), !s.hasSuffix("."), !s.hasSuffix("-"), !s.contains("..") else { return nil }
        var hasLetter = false
        for u in s.unicodeScalars {
            switch u.value {
            case 48...57, 45, 46: continue
            case 97...122: hasLetter = true
            default: return nil
            }
        }
        return hasLetter ? s : nil
    }
}

/// Downloads, caches and serves the filter lists for `AdBlocker`.
/// Lists live in Application Support/EyeLoaderAdLists (parsed, one JSON file per list); enabled state in UserDefaults.
/// Default: EasyList + OISD Small on (downloaded at first start, then re-checked weekly), EasyPrivacy off.
final class AdFilterStore: ObservableObject {
    static let shared = AdFilterStore()

    static let customKey = "eyeloader.adBlock.customLists"
    static let hideSlotsKey = "eyeloader.adBlock.hideSlots"
    static let autoUpdateKey = "eyeloader.adBlock.autoUpdate"
    private static let enabledPrefix = "eyeloader.adBlock.list."
    private static let maxDomains = 90_000
    private static let maxSelectors = 3_000
    private static let staleAfter: TimeInterval = 7 * 24 * 3600

    static let builtInLists: [AdFilterList] = [
        AdFilterList(id: "easylist", title: "EasyList",
                     detail: "Ad servers and common ad slots",
                     url: URL(string: "https://easylist.to/easylist/easylist.txt")!, defaultOn: true, isCustom: false),
        AdFilterList(id: "oisd-small", title: "OISD Small",
                     detail: "Ad, tracker and malware domains (about 50,000)",
                     url: URL(string: "https://small.oisd.nl/domainswild")!, defaultOn: true, isCustom: false),
        AdFilterList(id: "easyprivacy", title: "EasyPrivacy",
                     detail: "Trackers and analytics",
                     url: URL(string: "https://easylist.to/easylist/easyprivacy.txt")!, defaultOn: false, isCustom: false)
    ]

    struct Status {
        var domains: Int
        var selectors: Int
        var updated: Date
    }

    private struct Cached: Codable {
        var updated: Date
        var domains: [String]
        var selectors: [String]
    }

    @Published private(set) var status: [String: Status] = [:]
    @Published private(set) var updating: Set<String> = []
    @Published private(set) var errors: [String: String] = [:]

    private let lock = NSLock()
    private var cache: [String: Cached] = [:]
    private var started = false
    private let work = DispatchQueue(label: "eyeloader.adlists", qos: .utility)
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 180
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    private static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("EyeLoaderAdLists", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static func fileURL(_ id: String) -> URL {
        directory.appendingPathComponent(id + ".json")
    }

    // MARK: Lists

    static func customLists() -> [AdFilterList] {
        let text = UserDefaults.standard.string(forKey: customKey) ?? ""
        var seen = Set<String>()
        var result: [AdFilterList] = []
        for raw in text.components(separatedBy: .whitespacesAndNewlines) {
            guard raw.lowercased().hasPrefix("https://"), let url = URL(string: raw), let host = url.host,
                  seen.insert(raw).inserted else { continue }
            let hash = SHA256.hash(data: Data(raw.utf8)).prefix(5).map { String(format: "%02x", $0) }.joined()
            result.append(AdFilterList(id: "custom-" + hash, title: host, detail: raw, url: url,
                                       defaultOn: true, isCustom: true))
        }
        return result
    }

    static func allLists() -> [AdFilterList] { builtInLists + customLists() }

    static func isEnabled(_ list: AdFilterList) -> Bool {
        UserDefaults.standard.object(forKey: enabledPrefix + list.id) as? Bool ?? list.defaultOn
    }

    func setEnabled(_ list: AdFilterList, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.enabledPrefix + list.id)
        objectWillChange.send()
        lock.lock()
        let hasData = cache[list.id] != nil
        lock.unlock()
        if on && !hasData { update(list) } else { AdBlocker.shared.refresh() }
    }

    // MARK: Start / update

    /// Loads the saved lists, then downloads missing ones and refreshes old ones (weekly). Safe to call more than once.
    func start() {
        guard !started else { return }
        started = true
        work.async { [weak self] in
            guard let self = self else { return }
            var loaded: [String: Cached] = [:]
            for list in Self.allLists() {
                if let data = try? Data(contentsOf: Self.fileURL(list.id)),
                   let cached = try? JSONDecoder().decode(Cached.self, from: data) {
                    loaded[list.id] = cached
                }
            }
            self.lock.lock()
            self.cache = loaded
            self.lock.unlock()
            DispatchQueue.main.async {
                for (id, c) in loaded {
                    self.status[id] = Status(domains: c.domains.count, selectors: c.selectors.count, updated: c.updated)
                }
                AdBlocker.shared.refresh()
                self.autoUpdate()
            }
        }
    }

    private func autoUpdate() {
        guard AdBlocker.isEnabled else { return }
        let auto = UserDefaults.standard.object(forKey: Self.autoUpdateKey) as? Bool ?? true
        for list in Self.allLists() where Self.isEnabled(list) {
            lock.lock()
            let updated = cache[list.id]?.updated
            lock.unlock()
            if let updated = updated {
                if auto && Date().timeIntervalSince(updated) > Self.staleAfter { update(list) }
            } else {
                update(list)
            }
        }
    }

    /// Re-downloads every enabled list (main thread).
    func updateAll() {
        for list in Self.allLists() where Self.isEnabled(list) { update(list) }
    }

    /// Downloads one list (main thread). Old data stays in use when the download fails.
    func update(_ list: AdFilterList) {
        guard !updating.contains(list.id) else { return }
        updating.insert(list.id)
        errors[list.id] = nil
        session.dataTask(with: list.url) { [weak self] data, response, error in
            guard let self = self else { return }
            self.work.async { self.finishDownload(list, data: data, response: response, error: error) }
        }.resume()
    }

    private func finishDownload(_ list: AdFilterList, data: Data?, response: URLResponse?, error: Error?) {
        var message: String?
        var result: Cached?
        if let error = error {
            message = error.localizedDescription
        } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            message = "Server answered \(http.statusCode)"
        } else if let data = data, data.count < 40_000_000,
                  let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) {
            let parsed = AdFilterParser.parse(text)
            if parsed.domains.isEmpty && parsed.selectors.isEmpty {
                message = "No usable rules found in this list"
            } else {
                let cached = Cached(updated: Date(),
                                    domains: Array(Set(parsed.domains)).sorted(),
                                    selectors: Array(parsed.selectors.prefix(Self.maxSelectors)))
                if let blob = try? JSONEncoder().encode(cached) {
                    try? blob.write(to: Self.fileURL(list.id), options: .atomic)
                }
                result = cached
            }
        } else {
            message = "Could not read the list"
        }
        DispatchQueue.main.async {
            self.updating.remove(list.id)
            if let c = result {
                self.lock.lock()
                self.cache[list.id] = c
                self.lock.unlock()
                self.status[list.id] = Status(domains: c.domains.count, selectors: c.selectors.count, updated: c.updated)
                self.errors[list.id] = nil
                AdBlocker.shared.refresh()
            } else {
                self.errors[list.id] = message ?? "Update failed"
            }
        }
    }

    /// Removes the saved data of a list (used when a custom list is deleted).
    func forget(_ list: AdFilterList) {
        lock.lock()
        cache[list.id] = nil
        lock.unlock()
        try? FileManager.default.removeItem(at: Self.fileURL(list.id))
        status[list.id] = nil
        errors[list.id] = nil
        AdBlocker.shared.refresh()
    }

    // MARK: Data for AdBlocker

    /// Cheap fingerprint of the enabled lists and their download times (changes when the rules would change).
    func signature() -> String {
        let lists = Self.allLists().filter { Self.isEnabled($0) }
        lock.lock()
        defer { lock.unlock() }
        return lists.map { "\($0.id)@\(Int(cache[$0.id]?.updated.timeIntervalSince1970 ?? 0))" }
            .joined(separator: ",")
    }

    /// Blocked domains (parents cover their subdomains, capped) and hiding selectors of all enabled lists.
    func combined() -> (domains: [String], selectors: [String]) {
        let lists = Self.allLists().filter { Self.isEnabled($0) }
        var domains: [String] = []
        var selectors: [String] = []
        var seenSelectors = Set<String>()
        lock.lock()
        for list in lists {
            guard let c = cache[list.id] else { continue }
            domains.append(contentsOf: c.domains)
            for s in c.selectors where seenSelectors.insert(s).inserted { selectors.append(s) }
        }
        lock.unlock()
        return (Self.prune(domains), Array(selectors.prefix(Self.maxSelectors)))
    }

    /// De-duplicates and drops every domain whose parent domain is already in the list.
    static func prune(_ all: [String]) -> [String] {
        let set = Set(all)
        var out: [String] = []
        out.reserveCapacity(set.count)
        for d in set.sorted() {
            var rest = Substring(d)
            var covered = false
            while let dot = rest.firstIndex(of: ".") {
                rest = rest[rest.index(after: dot)...]
                if !rest.contains(".") { break }
                if set.contains(String(rest)) { covered = true; break }
            }
            if !covered { out.append(d) }
        }
        return Array(out.prefix(maxDomains))
    }
}
