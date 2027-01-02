import Foundation

/// Remembers where each media file stopped, so the player can continue from there.
/// Key = file name inside Documents/Downloads (names are unique there). The saved length must match the file's
/// length, so a different file that reuses a name never gets a wrong position.
enum PlaybackPositionStore {
    private struct Entry: Codable {
        var position: Double
        var duration: Double
        var updated: Date
    }

    private static let storageKey = "eyeloader.playbackPositions"
    private static let maxEntries = 300
    /// Nothing is saved for the first seconds or the last seconds of a file (it counts as not started / finished).
    private static let minPosition = 5.0
    private static let endMargin = 10.0

    private static func load() -> [String: Entry] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return decoded
    }

    private static func store(_ entries: [String: Entry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    /// Saved position in seconds, or nil when there is nothing sensible to continue from.
    static func position(for key: String, duration: Double) -> Double? {
        guard duration.isFinite, duration > 0, let entry = load()[key],
              abs(entry.duration - duration) < 1.5,
              entry.position >= minPosition,
              entry.position <= duration - endMargin else { return nil }
        return entry.position
    }

    /// Saves the position; near the start or the end the entry is removed instead.
    static func save(position: Double, duration: Double, for key: String) {
        guard position.isFinite, duration.isFinite, duration > 0 else { return }
        var all = load()
        if position >= minPosition && position <= duration - endMargin {
            all[key] = Entry(position: position, duration: duration, updated: Date())
            if all.count > maxEntries {
                let oldest = all.sorted { $0.value.updated < $1.value.updated }.prefix(all.count - maxEntries)
                for pair in oldest { all[pair.key] = nil }
            }
        } else {
            all[key] = nil
        }
        store(all)
    }

    /// Moves a saved position to the filename key used after a download is renamed.
    static func migrate(from oldKey: String, to newKey: String) {
        guard oldKey != newKey else { return }
        var all = load()
        guard let entry = all.removeValue(forKey: oldKey) else { return }
        all[newKey] = entry
        store(all)
    }
}
