import SwiftUI
import Combine
import WebKit

/// What is saved per tab so the session survives an app termination (URLs / titles / pin state / order / active tab).
private struct SavedTab: Codable {
    var url: URL?
    var title: String
    /// Optional so sessions written by older app versions still decode.
    var isPinned: Bool?
}

private struct SavedSession: Codable {
    var tabs: [SavedTab]
    var activeIndex: Int
}

/// Lightweight snapshot for reopening a closed tab without retaining its WKWebView.
struct RecentlyClosedTab: Codable, Identifiable {
    let id: UUID
    let url: URL?
    let title: String
    let wasHome: Bool
    let closedAt: Date

    init(id: UUID = UUID(), url: URL?, title: String, wasHome: Bool, closedAt: Date = Date()) {
        self.id = id
        self.url = url
        self.title = title
        self.wasHome = wasHome
        self.closedAt = closedAt
    }
}

final class BrowserManager: ObservableObject {
    private static let sessionKey = "eyeloader.tabs.session"
    private static let recentlyClosedKey = "eyeloader.tabs.recentlyClosed"
    private static let recentlyClosedLimit = 20

    @Published private(set) var tabs: [BrowserTab] = []
    @Published private(set) var recentlyClosedTabs: [RecentlyClosedTab] = []
    @Published var activeTabID: UUID?
    /// A tapped .user.js link that waits for the install prompt (shown by RootView).
    @Published var pendingUserScriptURL: URL?

    let history: HistoryStore
    let userScripts: UserScriptStore
    private var cancellables = Set<AnyCancellable>()

    init(history: HistoryStore, userScripts: UserScriptStore) {
        self.history = history
        self.userScripts = userScripts
        recentlyClosedTabs = Persistence.load([RecentlyClosedTab].self, key: Self.recentlyClosedKey) ?? []

        // Scripts or the master switch changed: refresh every open tab (applies from the next page load).
        Publishers.CombineLatest(userScripts.$scripts, userScripts.$enabled)
            .dropFirst()
            .sink { [weak self] scripts, enabled in
                let compiled = UserScriptCompiler.compile(scripts, enabled: enabled)
                self?.tabs.forEach { $0.setUserScripts(compiled) }
            }
            .store(in: &cancellables)

        // GM_setValue / GM_deleteValue changed something: rebuild so the next page loads start from fresh values.
        UserScriptValueStore.shared.changes
            .debounce(for: .milliseconds(400), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                guard let self = self else { return }
                let compiled = self.userScripts.compiled
                self.tabs.forEach { $0.setUserScripts(compiled) }
            }
            .store(in: &cancellables)

        // Ad blocker: the compiled rule list is built asynchronously (and rebuilt when its settings change);
        // every open tab gets the current one, new tabs pick it up in makeTab.
        AdBlocker.shared.start()
        AdBlocker.shared.$ruleList
            .receive(on: DispatchQueue.main)
            .sink { [weak self] list in
                guard let self = self else { return }
                self.tabs.forEach { self.applyAdRules(list, to: $0) }
            }
            .store(in: &cancellables)

        // GM_ bridge wiring (script lookup, value change broadcast, GM_openInTab).
        let bridge = UserScriptBridge.shared
        bridge.scriptProvider = { [weak userScripts] id in
            userScripts?.scripts.first(where: { $0.id == id })
        }
        bridge.liveWebViews = { [weak self] in
            self?.tabs.map { $0.webView } ?? []
        }
        bridge.openTabHandler = { [weak self] url, active, source in
            guard let self = self else { return }
            let parent = self.tabs.first(where: { $0.webView === source })
            let previous = self.activeTabID
            self.newTab(url: url, parent: parent)
            if !active, let previous = previous { self.activeTabID = previous }
        }

        // Tabs from the last run come back first; the saving pipeline starts only afterwards.
        if !restoreSession() {
            newTab()
        }
        observeSession()
    }

    var activeTab: BrowserTab? {
        tabs.first { $0.id == activeTabID }
    }

    /// Replaces the content rule list of one tab's web view (nil = ad blocking off). Applies from its next load.
    private func applyAdRules(_ list: WKContentRuleList?, to tab: BrowserTab) {
        let controller = tab.webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if let list = list { controller.add(list) }
    }

    /// Creates a fully wired tab and appends it. Does not select it or load anything.
    private func makeTab(parent: BrowserTab?) -> BrowserTab {
        let tab = BrowserTab()
        tab.parentID = parent?.id
        UserScriptBridge.shared.attach(to: tab.webView)
        tab.setUserScripts(userScripts.compiled)
        applyAdRules(AdBlocker.shared.ruleList, to: tab)
        tab.onVisit = { [weak self] title, url in
            guard BrowserSettings.saveHistory else { return }
            self?.history.add(title: title, url: url)
        }
        tab.onOpenInNewTab = { [weak self, weak tab] request in
            guard let self = self, let source = tab, let target = request.url else { return }
            self.newTab(url: target, parent: source)
        }
        tab.onRequestClose = { [weak self, weak tab] in
            guard let self = self, let tab = tab else { return }
            self.closeTab(tab)
        }
        tab.onUserScriptLink = { [weak self] url in
            self?.pendingUserScriptURL = url
        }
        tabs.append(tab)
        return tab
    }

    /// `parent` = the tab that opened this one (popup / target=_blank). Back on its first page closes it
    /// and returns to the parent.
    @discardableResult
    func newTab(url: URL? = nil, parent: BrowserTab? = nil) -> BrowserTab {
        let tab = makeTab(parent: parent)
        activeTabID = tab.id
        if let url = url {
            tab.load(url)
        }
        return tab
    }

    func select(_ tab: BrowserTab) {
        let changed = activeTabID != tab.id
        activeTabID = tab.id
        // A restored tab loads its page the first time it is switched to.
        if changed { tab.resumeRestoredIfNeeded() }
    }

    /// Pin/unpin a tab. Pinned tabs are kept before regular tabs without changing their relative order.
    func togglePin(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tab.isPinned.toggle()
        tabs.remove(at: index)
        if tab.isPinned {
            let insertionIndex = tabs.firstIndex(where: { !$0.isPinned }) ?? tabs.endIndex
            tabs.insert(tab, at: insertionIndex)
        } else {
            tabs.append(tab)
        }
        saveSession()
    }

    /// Reopens the newest closed tab, or a selected entry from the Recently Closed list.
    func restoreRecentlyClosed(_ id: UUID? = nil) {
        let targetIndex = id.flatMap { target in recentlyClosedTabs.firstIndex(where: { $0.id == target }) }
            ?? (id == nil && !recentlyClosedTabs.isEmpty ? 0 : nil)
        guard let index = targetIndex else { return }

        // Persist the reopened tab before removing its recovery entry. If the app exits between writes,
        // a duplicate recovery entry is safer than losing the tab entirely.
        let item = recentlyClosedTabs[index]
        let tab = makeTab(parent: nil)
        if let url = item.url {
            tab.restore(url: url, title: item.title, startOnHome: item.wasHome)
        }
        activeTabID = tab.id
        if !item.wasHome {
            tab.resumeRestoredIfNeeded()
        }
        saveSession()
        recentlyClosedTabs.remove(at: index)
        Persistence.save(recentlyClosedTabs, key: Self.recentlyClosedKey)
    }

    private func rememberClosedTab(_ tab: BrowserTab) {
        let scheme = tab.url?.scheme?.lowercased() ?? ""
        let restorableURL = ["http", "https"].contains(scheme) ? tab.url : nil
        let item = RecentlyClosedTab(url: restorableURL, title: tab.title, wasHome: tab.isHome)
        recentlyClosedTabs.insert(item, at: 0)
        if recentlyClosedTabs.count > Self.recentlyClosedLimit {
            recentlyClosedTabs.removeLast(recentlyClosedTabs.count - Self.recentlyClosedLimit)
        }
        Persistence.save(recentlyClosedTabs, key: Self.recentlyClosedKey)
    }

    func closeTab(_ tab: BrowserTab) {
        guard !tab.isPinned,
              let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let wasActive = tab.id == activeTabID
        rememberClosedTab(tab)
        let parentID = tab.parentID
        tab.playRequest = nil
        tab.releasePlayerModel()
        if !tab.handedOffDownload {
            tab.webView.stopLoading()
        }
        UserScriptBridge.shared.detach(tab.webView)
        tabs.remove(at: index)

        if tabs.isEmpty {
            newTab()
        } else if wasActive {
            if let pid = parentID, tabs.contains(where: { $0.id == pid }) {
                activeTabID = pid
            } else {
                activeTabID = tabs[min(index, tabs.count - 1)].id
            }
            activeTab?.resumeRestoredIfNeeded()
        }
    }

    /// Close regular tabs only. Pinned tabs are intentionally preserved by Close All.
    func closeAll() {
        let pinned = tabs.filter { $0.isPinned }
        let removable = tabs.filter { !$0.isPinned }
        for tab in removable {
            tab.playRequest = nil
            tab.releasePlayerModel()
            tab.webView.stopLoading()
            UserScriptBridge.shared.detach(tab.webView)
        }
        tabs = pinned
        if pinned.isEmpty {
            newTab()
        } else if !pinned.contains(where: { $0.id == activeTabID }) {
            activeTabID = pinned.first?.id
            activeTab?.resumeRestoredIfNeeded()
        }
    }

    // MARK: Tab persistence

    /// Rebuilds the saved tabs (order, titles, URLs). Pages are not loaded: the active tab opens on the clean
    /// start page (its page is one back-tap away), other tabs load when they are first switched to.
    private func restoreSession() -> Bool {
        guard let saved = Persistence.load(SavedSession.self, key: Self.sessionKey),
              !saved.tabs.isEmpty else { return false }
        let active = min(max(saved.activeIndex, 0), saved.tabs.count - 1)
        for (index, item) in saved.tabs.enumerated() {
            let tab = makeTab(parent: nil)
            tab.isPinned = item.isPinned ?? false
            if let url = item.url {
                tab.restore(url: url, title: item.title, startOnHome: index == active)
            }
            if index == active { activeTabID = tab.id }
        }
        return true
    }

    func saveSession() {
        let items = tabs.map { tab -> SavedTab in
            let scheme = tab.url?.scheme?.lowercased() ?? ""
            let url = ["http", "https"].contains(scheme) ? tab.url : nil
            return SavedTab(url: url, title: tab.title, isPinned: tab.isPinned)
        }
        let index = tabs.firstIndex(where: { $0.id == activeTabID }) ?? 0
        Persistence.save(SavedSession(tabs: items, activeIndex: index), key: Self.sessionKey)
    }

    /// Saves (debounced) whenever tabs, their URLs / titles or the active tab change, and right away when the
    /// app leaves the foreground so a termination from the app switcher loses nothing.
    private func observeSession() {
        let tabChanges = $tabs
            .map { tabs -> AnyPublisher<Void, Never> in
                Publishers.MergeMany(tabs.map { tab in
                    tab.$url.map { _ in () }
                        .merge(with: tab.$title.map { _ in () })
                        .merge(with: tab.$isPinned.map { _ in () })
                        .eraseToAnyPublisher()
                })
                .eraseToAnyPublisher()
            }
            .switchToLatest()

        Publishers.Merge3(
            $tabs.map { _ in () },
            $activeTabID.map { _ in () },
            tabChanges
        )
        .debounce(for: .milliseconds(800), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.saveSession() }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification))
            .sink { [weak self] _ in self?.saveSession() }
            .store(in: &cancellables)
    }
}
