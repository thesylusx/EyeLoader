import SwiftUI

/// One row of the address-bar suggestion list (a bookmark or a history page).
struct AddressSuggestion: Identifiable, Equatable {
    enum Kind { case bookmark, history }

    let id: String
    let kind: Kind
    let title: String
    let url: URL

    var subtitle: String { AddressSuggestionEngine.subtitle(for: url) }
}

/// Pure matching logic (no UI, nothing is written to storage).
/// Every typed word must appear in the title or the address. Bookmarks rank above history,
/// address / title prefix matches rank higher, equal scores keep the stores' own order (newest history first).
enum AddressSuggestionEngine {
    static let maxResults = 6

    static func suggestions(for query: String,
                            bookmarks: [Bookmark],
                            history: [HistoryEntry]) -> [AddressSuggestion] {
        let tokens = query.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map { String($0) }
        guard let first = tokens.first else { return [] }

        var seen = Set<String>()
        var ranked: [(score: Int, order: Int, item: AddressSuggestion)] = []

        func consider(title: String, url: URL, kind: AddressSuggestion.Kind) {
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
            let key = normalizedKey(url)
            guard !seen.contains(key) else { return }

            let host = plainHost(url)
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let shownTitle = trimmed.isEmpty ? host : trimmed
            let haystack = (shownTitle + " " + url.absoluteString).lowercased()
            guard tokens.allSatisfy({ haystack.contains($0) }) else { return }
            seen.insert(key)

            var score = 0
            if host.hasPrefix(first) {
                score = 3
            } else if shownTitle.lowercased().hasPrefix(first) {
                score = 2
            } else if host.contains(first) {
                score = 1
            }
            if kind == .bookmark { score += 2 }

            let item = AddressSuggestion(id: key, kind: kind, title: shownTitle, url: url)
            ranked.append((score: score, order: ranked.count, item: item))
        }

        for bookmark in bookmarks { consider(title: bookmark.title, url: bookmark.url, kind: .bookmark) }
        for entry in history { consider(title: entry.title, url: entry.url, kind: .history) }

        return ranked
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .prefix(maxResults)
            .map { $0.item }
    }

    static func plainHost(_ url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Same page with or without scheme / www / trailing slash counts as one entry.
    static func normalizedKey(_ url: URL) -> String {
        var path = url.path
        while path.hasSuffix("/") { path.removeLast() }
        let query = url.query.map { "?" + $0 } ?? ""
        return plainHost(url) + path + query
    }

    static func subtitle(for url: URL) -> String {
        normalizedKey(url)
    }
}

/// Suggestion rows shown directly above the address field while typing.
/// Tap a row = open it; the arrow on the right copies the address into the field to edit it.
struct AddressSuggestionList: View {
    let items: [AddressSuggestion]
    let onOpen: (URL) -> Void
    let onFill: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                HStack(spacing: 0) {
                    Button { onOpen(item.url) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.kind == .bookmark ? "star.fill" : "clock")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(item.kind == .bookmark ? Theme.accent : Theme.textSecondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(item.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button { onFill(item.url) } label: {
                        Image(systemName: "arrow.up.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, 16)

                if item.id != items.last?.id {
                    Divider().padding(.leading, 50)
                }
            }
        }
        .padding(.vertical, 4)
        .background(Theme.background)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.surfaceStroke).frame(height: 1)
        }
    }
}
