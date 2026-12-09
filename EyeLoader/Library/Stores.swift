import Foundation

// MARK: - Persistence helper (UserDefaults + JSON)

enum Persistence {
    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - History

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
    var date: Date
}

final class HistoryStore: ObservableObject {
    private static let key = "eyeloader.history"
    private static let limit = 500

    @Published private(set) var entries: [HistoryEntry]

    init() {
        entries = Persistence.load([HistoryEntry].self, key: Self.key) ?? []
    }

    func add(title: String, url: URL) {
        if let first = entries.first, first.url == url {
            entries[0].title = title
            entries[0].date = Date()
        } else {
            entries.insert(HistoryEntry(title: title, url: url, date: Date()), at: 0)
        }
        if entries.count > Self.limit {
            entries.removeLast(entries.count - Self.limit)
        }
        save()
    }

    func remove(at offsets: IndexSet) {
        entries.remove(atOffsets: offsets)
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    private func save() {
        Persistence.save(entries, key: Self.key)
    }
}

// MARK: - Bookmarks

struct Bookmark: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
}

final class BookmarkStore: ObservableObject {
    private static let key = "eyeloader.bookmarks"

    @Published private(set) var items: [Bookmark]

    init() {
        items = Persistence.load([Bookmark].self, key: Self.key) ?? []
    }

    func contains(_ url: URL) -> Bool {
        items.contains { $0.url == url }
    }

    func toggle(title: String, url: URL) {
        if let index = items.firstIndex(where: { $0.url == url }) {
            items.remove(at: index)
        } else {
            items.insert(Bookmark(title: title, url: url), at: 0)
        }
        save()
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    private func save() {
        Persistence.save(items, key: Self.key)
    }
}

// MARK: - Quick shortcuts (start page grid)

struct Shortcut: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
}

final class ShortcutStore: ObservableObject {
    private static let key = "eyeloader.shortcuts"

    private static let defaultList: [(String, String)] = [
        ("Google", "https://www.google.com"),
        ("YouTube", "https://m.youtube.com"),
        ("Facebook", "https://m.facebook.com"),
        ("Instagram", "https://www.instagram.com"),
        ("Wikipedia", "https://www.wikipedia.org"),
        ("GitHub", "https://github.com"),
        ("Reddit", "https://www.reddit.com"),
        ("Gmail", "https://mail.google.com")
    ]

    @Published private(set) var items: [Shortcut]

    init() {
        if let saved = Persistence.load([Shortcut].self, key: Self.key) {
            items = saved
        } else {
            items = Self.makeDefaults()
        }
    }

    private static func makeDefaults() -> [Shortcut] {
        defaultList.compactMap { entry in
            guard let url = URL(string: entry.1) else { return nil }
            return Shortcut(title: entry.0, url: url)
        }
    }

    func add(title: String, url: URL) {
        guard !items.contains(where: { $0.url == url }) else { return }
        items.append(Shortcut(title: title, url: url))
        save()
    }

    func remove(_ shortcut: Shortcut) {
        items.removeAll { $0.id == shortcut.id }
        save()
    }

    func resetToDefaults() {
        items = Self.makeDefaults()
        save()
    }

    private func save() {
        Persistence.save(items, key: Self.key)
    }
}
