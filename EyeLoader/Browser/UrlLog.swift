import SwiftUI
import WebKit

// MARK: - Model

/// One address reported by the userscript through the `novaSurfUrlLog` message handler.
struct LoggedURL: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    /// Page the script was running on (used as Referer when the file is downloaded).
    let page: URL?

    var isHLS: Bool {
        url.path.lowercased().hasSuffix(".m3u8") || url.absoluteString.lowercased().contains(".m3u8")
    }

    var kindLabel: String {
        if isHLS { return "HLS · m3u8" }
        let ext = url.pathExtension.uppercased()
        return ext.isEmpty ? "FILE" : ext
    }
}

// MARK: - Store

/// Unique addresses a userscript reported for ONE tab. Lives as long as the tab (it is not cleared by page loads,
/// so a link sent just before a redirect is not lost); the sheet has a Clear button.
final class UrlLogStore: ObservableObject {
    /// window.webkit.messageHandlers.novaSurfUrlLog.postMessage(...)
    static let handlerName = "novaSurfUrlLog"
    private static let maxItems = 300

    /// Newest first.
    @Published private(set) var entries: [LoggedURL] = [] {
        didSet {
            if entries.count != oldValue.count { onCountChange?(entries.count) }
        }
    }

    var onCountChange: ((Int) -> Void)?
    private var known = Set<String>()

    /// Adds every new http(s) address (relative ones are resolved against `base`). Duplicates are ignored.
    func add(_ raw: [String], base: URL?, page: URL?) {
        var fresh: [LoggedURL] = []
        for text in raw {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count < 4096,
                  let url = URL(string: trimmed, relativeTo: base)?.absoluteURL,
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  url.host != nil else { continue }
            guard known.insert(url.absoluteString).inserted else { continue }
            fresh.append(LoggedURL(url: url, page: page))
        }
        guard !fresh.isEmpty else { return }
        var list = Array(fresh.reversed()) + entries
        if list.count > Self.maxItems {
            for dropped in list[Self.maxItems...] { known.remove(dropped.url.absoluteString) }
            list = Array(list.prefix(Self.maxItems))
        }
        entries = list
    }

    func clear() {
        known.removeAll()
        if !entries.isEmpty { entries = [] }
    }
}

// MARK: - Message proxy

/// WKUserContentController keeps its handlers alive, so the handler only holds the store weakly (no retain cycle).
/// Accepts a String, a Dictionary (`url` / `src` / `href` and / or `urls`: [..]) or an Array of those.
final class UrlLogMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var store: UrlLogStore?

    init(_ store: UrlLogStore) {
        self.store = store
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let strings = Self.extract(message.body)
        guard !strings.isEmpty else { return }
        let base = message.frameInfo.request.url
        store?.add(strings, base: base, page: message.webView?.url ?? base)
    }

    private static func extract(_ body: Any) -> [String] {
        switch body {
        case let text as String:
            return [text]
        case let dict as [String: Any]:
            var out: [String] = []
            for key in ["url", "src", "href"] {
                if let text = dict[key] as? String {
                    out.append(text)
                    break
                }
            }
            if let list = dict["urls"] as? [Any] {
                for item in list { out.append(contentsOf: Self.extract(item)) }
            }
            return out
        case let list as [Any]:
            var out: [String] = []
            for item in list { out.append(contentsOf: Self.extract(item)) }
            return out
        default:
            return []
        }
    }
}

// MARK: - Sheet

/// Menu > URL Log: the addresses the userscript sent, copy with one tap or download directly.
/// Direct files go to the download engine; m3u8 playlists are handed to the normal video list (quality picker).
struct UrlLogSheet: View {
    let tab: BrowserTab
    @ObservedObject private var store: UrlLogStore
    @Environment(\.dismiss) private var dismiss
    @State private var showMedia = false

    init(tab: BrowserTab) {
        self.tab = tab
        self.store = tab.urlLog
    }

    var body: some View {
        NavigationStack {
            List {
                if store.entries.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No URLs received yet")
                                .font(.headline)
                            Text("Addresses your userscript sends to novaSurfUrlLog show up here.")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                } else {
                    ForEach(store.entries) { entry in
                        row(entry)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("URL Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Clear") { store.clear() }
                        .disabled(store.entries.isEmpty)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface))
                    }
                    .accessibilityLabel("Close URL Log")
                }
            }
            .sheet(isPresented: $showMedia) {
                MediaSheet(detector: tab.detector)
            }
        }
    }

    private func row(_ entry: LoggedURL) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.kindLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.accent)
                Text(verbatim: entry.url.absoluteString)
                    .font(.footnote)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(3)
                    .truncationMode(.middle)
                if let host = entry.url.host {
                    Text(host)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button {
                copy(entry)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 18))
                    .foregroundColor(Theme.accent)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            Button {
                download(entry)
            } label: {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(Theme.accent)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
        }
        .contextMenu {
            Button {
                copy(entry)
            } label: {
                Label("Copy URL", systemImage: "doc.on.doc")
            }
        }
    }

    private func copy(_ entry: LoggedURL) {
        UIPasteboard.general.string = entry.url.absoluteString
        DownloadManager.shared.showToast("URL copied")
    }

    private func download(_ entry: LoggedURL) {
        if entry.isHLS {
            // Same path as a page-detected stream: playlist is read, qualities are listed, then downloaded.
            var message: [String: Any] = ["url": entry.url.absoluteString, "kind": "hls"]
            if let page = entry.page { message["page"] = page.absoluteString }
            tab.detector.receive(message)
            showMedia = true
            return
        }
        var media = DetectedMedia(url: entry.url, kind: .file)
        media.pageTitle = tab.title
        media.pageURL = entry.page
        let name = media.fileName(ext: media.saveExtension)
        tab.requestContext { ctx in
            DownloadManager.shared.enqueue(url: entry.url,
                                           suggestedName: name,
                                           referer: entry.page ?? ctx.referer,
                                           userAgent: ctx.userAgent,
                                           cookies: ctx.cookies)
        }
        DownloadManager.shared.showToast("Download started")
    }
}
