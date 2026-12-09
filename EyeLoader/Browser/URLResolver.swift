import Foundation

enum SearchEngine: String, CaseIterable, Identifiable {
    case google, duckDuckGo, bing

    static let storageKey = "eyeloader.searchEngine"

    static var current: SearchEngine {
        SearchEngine(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .google
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .google: return "Google"
        case .duckDuckGo: return "DuckDuckGo"
        case .bing: return "Bing"
        }
    }

    private var endpoint: String {
        switch self {
        case .google: return "https://www.google.com/search"
        case .duckDuckGo: return "https://duckduckgo.com/"
        case .bing: return "https://www.bing.com/search"
        }
    }

    func searchURL(for query: String) -> URL? {
        guard var components = URLComponents(string: endpoint) else { return nil }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        return components.url
    }
}

enum URLResolver {
    /// Turns address-bar input into a URL: full URL, bare domain, or a web search.
    static func resolve(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if !text.contains(" ") {
            if text.contains("://"), let url = URL(string: text) {
                return url
            }
            if looksLikeHost(text), let url = URL(string: "https://" + text) {
                return url
            }
        }
        return SearchEngine.current.searchURL(for: text)
    }

    private static func looksLikeHost(_ text: String) -> Bool {
        let hostPart = text.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? text
        let host = hostPart.split(separator: ":").first.map(String.init) ?? hostPart

        if host.lowercased() == "localhost" { return true }

        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, parts.allSatisfy({ !$0.isEmpty }) else { return false }

        if parts.count == 4, parts.allSatisfy({ Int($0) != nil }) { return true }
        return (parts.last?.count ?? 0) >= 2
    }
}
