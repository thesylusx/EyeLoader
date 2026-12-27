import SwiftUI
import Combine
import WebKit

/// What is saved per tab so the session survives an app termination (URLs / titles / order / active tab only).
private struct SavedTab: Codable {
    var url: URL?
    var title: String
    var groupID: UUID?
}

struct TabGroup: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var sortOrder: Int
    var isCollapsed: Bool

    init(id: UUID = UUID(), name: String, sortOrder: Int, isCollapsed: Bool = false) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.isCollapsed = isCollapsed
    }
}

private struct SavedSession: Codable {
    var tabs: [SavedTab]
    var activeIndex: Int
    // Optional so sessions saved by earlier app versions continue to decode.
    var groups: [TabGroup]? = nil
}

/// Lightweight snapshot used to reopen a tab without retaining its WKWebView.
struct RecentlyClosedTab: Codable, Identifiable {
    let id: UUID
    let url: URL?
    let title: String
    let wasHome: Bool
    let closedAt: Date
    let groupID: UUID?

    init(id: UUID = UUID(), url: URL?, title: String, wasHome: Bool, closedAt: Date = Date(), groupID: UUID? = nil) {
        self.id = id
        self.url = url
        self.title = title
        self.wasHome = wasHome
        self.closedAt = closedAt
        self.groupID = groupID
    }
}

final class BrowserManager: ObservableObject {
    private static let sessionKey = "eyeloader.tabs.session"
    private static let sessionBackupKey = "eyeloader.tabs.session.preTabGroupsBackup"
    private static let recentlyClosedKey = "eyeloader.tabs.recentlyClosed"
    private static let recentlyClosedBackupKey = "eyeloader.tabs.recentlyClosed.preTabGroupsBackup"
    private static let recentlyClosedLimit = 20

    /// Keeps one byte-for-byte safety copy before the first Tab Groups migration write.
    private static func backupExistingData(for key: String, backupKey: String) {
        guard UserDefaults.standard.data(forKey: backupKey) == nil,
              let existing = UserDefaults.standard.data(forKey: key) else { return }
        UserDefaults.standard.set(existing, forKey: backupKey)
    }

    @Published private(set) var tabs: [BrowserTab] = []
    @Published private(set) var groups: [TabGroup] = []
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
        Self.backupExistingData(for: Self.sessionKey, backupKey: Self.sessionBackupKey)
        Self.backupExistingData(for: Self.recentlyClosedKey, backupKey: Self.recentlyClosedBackupKey)
        recentlyClosedTabs = Persistence.load([RecentlyClosedTab].self, key: Self.recentlyClosedKey) ?? []

        // Scripts or the master switch changed: refresh every open tab (applies from the next page load).
        Publishers.CombineLatest(userScripts.$scripts, userScripts.$enabled)
            .dropFirst()
            .sink { [weak self] scripts, enabled in
                let compiled = UserScriptCompiler.compile(scripts, enabled: enabled)
                guard let self = self else { return }
                self.tabs.forEach {
                    $0.setUserScripts(compiled)
                    UserScriptBridge.shared.updateHandlers(to: $0.webView, scripts: scripts, enabled: enabled)
                }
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
        // New windows/popups opened from a grouped tab stay in the same group.
        tab.groupID = parent?.groupID
        UserScriptBridge.shared.attach(to: tab.webView, scripts: userScripts.scripts, enabled: userScripts.enabled)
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
        // A manually opened blank tab joins the active tab's group; popups inherit from their explicit opener.
        let inheritedGroupID = parent?.groupID ?? activeTab?.groupID
        let tab = makeTab(parent: parent)
        if parent == nil { tab.groupID = inheritedGroupID }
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

    // MARK: Tab Groups

    /// Creates an empty persistent group. Empty groups are intentionally retained.
    @discardableResult
    func createGroup(name: String) -> TabGroup? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return nil }
        let group = TabGroup(name: cleanName, sortOrder: groups.count)
        groups.append(group)
        return group
    }

    func renameGroup(_ groupID: UUID, to name: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].name = cleanName
    }

    func toggleGroupCollapsed(_ groupID: UUID) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].isCollapsed.toggle()
    }

    func reorderGroup(_ groupID: UUID, to destination: Int) {
        var ordered = groups.sorted { $0.sortOrder < $1.sortOrder }
        guard let source = ordered.firstIndex(where: { $0.id == groupID }),
              !ordered.isEmpty else { return }
        let target = min(max(destination, 0), ordered.count - 1)
        guard source != target else { return }
        let moved = ordered.remove(at: source)
        ordered.insert(moved, at: target)
        groups = ordered.enumerated().map { index, group in
            var updated = group
            updated.sortOrder = index
            return updated
        }
    }

    /// Deleting a group never closes its tabs; membership is cleared and tab order is retained.
    func deleteGroup(_ groupID: UUID) {
        guard groups.contains(where: { $0.id == groupID }) else { return }
        tabs.filter { $0.groupID == groupID }.forEach { $0.groupID = nil }
        groups.removeAll { $0.id == groupID }
        groups = groups.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { index, group in
            var updated = group
            updated.sortOrder = index
            return updated
        }
    }

    /// Moves a tab to a group (or Ungrouped) and places it after the target section's current last tab.
    /// The BrowserTab and WKWebView objects are retained.
    func moveTab(_ tabID: UUID, toGroup requestedGroupID: UUID?) {
        guard let source = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let targetGroupID = requestedGroupID.flatMap { id in
            groups.contains(where: { $0.id == id }) ? id : nil
        }
        guard tabs[source].groupID != targetGroupID else { return }

        let tab = tabs.remove(at: source)
        tab.groupID = targetGroupID
        let insertionIndex = tabs.lastIndex(where: { $0.groupID == targetGroupID }).map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: insertionIndex)
    }

    /// Moves an existing tab to a final array index without recreating its WKWebView.
    /// Assigning the reordered array back to the @Published property triggers observeSession().
    func reorderTab(_ tabID: UUID, to destination: Int) {
        guard let source = tabs.firstIndex(where: { $0.id == tabID }),
              !tabs.isEmpty else { return }

        let target = min(max(destination, 0), tabs.count - 1)
        guard source != target else { return }

        var reordered = tabs
        let movedTab = reordered.remove(at: source)
        reordered.insert(movedTab, at: target)
        tabs = reordered
    }

    /// Opens a second tab at the same page URL. Web history and in-page state are intentionally not cloned.
    func duplicateTab(_ tab: BrowserTab) {
        guard tabs.contains(where: { $0.id == tab.id }) else { return }
        guard !tab.isHome, let url = tab.url else {
            let duplicate = newTab()
            duplicate.groupID = tab.groupID
            return
        }

        let duplicate = makeTab(parent: nil)
        duplicate.groupID = tab.groupID
        duplicate.restore(url: url, title: tab.title, startOnHome: false)
        activeTabID = duplicate.id
        duplicate.resumeRestoredIfNeeded()
    }

    /// Reopens the newest closed tab, or a specific item selected from the Recently Closed menu.
    func restoreRecentlyClosed(_ id: UUID? = nil) {
        let targetIndex: Int?
        if let id = id {
            targetIndex = recentlyClosedTabs.firstIndex(where: { $0.id == id })
        } else {
            targetIndex = recentlyClosedTabs.isEmpty ? nil : 0
        }
        guard let index = targetIndex else { return }

        // Keep the Recently Closed entry until the restored tab has been written to the
        // main session. If the app is terminated between these writes, a duplicate
        // Recently Closed entry is safer than losing the tab entirely.
        let item = recentlyClosedTabs[index]

        let tab = makeTab(parent: nil)
        tab.groupID = item.groupID.flatMap { id in groups.contains(where: { $0.id == id }) ? id : nil }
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
        let item = RecentlyClosedTab(url: restorableURL,
                                     title: tab.title,
                                     wasHome: tab.isHome,
                                     groupID: tab.groupID)
        recentlyClosedTabs.insert(item, at: 0)
        if recentlyClosedTabs.count > Self.recentlyClosedLimit {
            recentlyClosedTabs.removeLast(recentlyClosedTabs.count - Self.recentlyClosedLimit)
        }
        Persistence.save(recentlyClosedTabs, key: Self.recentlyClosedKey)
    }

    func closeTab(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let wasActive = tab.id == activeTabID
        let parentID = tab.parentID
        rememberClosedTab(tab)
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

    func closeAll() {
        tabs.forEach {
            $0.webView.stopLoading()
            UserScriptBridge.shared.detach($0.webView)
        }
        tabs.removeAll()
        newTab()
    }

    // MARK: Tab persistence

    /// Rebuilds the saved tabs (order, titles, URLs). Pages are not loaded: the active tab opens on the clean
    /// start page (its page is one back-tap away), other tabs load when they are first switched to.
    private func restoreSession() -> Bool {
        guard let saved = Persistence.load(SavedSession.self, key: Self.sessionKey),
              !saved.tabs.isEmpty else { return false }
        groups = (saved.groups ?? []).sorted { $0.sortOrder < $1.sortOrder }
        let validGroupIDs = Set(groups.map(\.id))
        let active = min(max(saved.activeIndex, 0), saved.tabs.count - 1)
        for (index, item) in saved.tabs.enumerated() {
            let tab = makeTab(parent: nil)
            tab.groupID = item.groupID.flatMap { validGroupIDs.contains($0) ? $0 : nil }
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
            return SavedTab(url: url, title: tab.title, groupID: tab.groupID)
        }
        let index = tabs.firstIndex(where: { $0.id == activeTabID }) ?? 0
        let orderedGroups = groups.sorted { $0.sortOrder < $1.sortOrder }
        Persistence.save(SavedSession(tabs: items, activeIndex: index, groups: orderedGroups), key: Self.sessionKey)
    }

    /// Saves (debounced) whenever tabs, their URLs / titles or the active tab change, and right away when the
    /// app leaves the foreground so a termination from the app switcher loses nothing.
    private func observeSession() {
        let tabChanges = $tabs
            .map { tabs -> AnyPublisher<Void, Never> in
                Publishers.MergeMany(tabs.map { tab in
                    tab.$url.map { _ in () }
                        .merge(with: tab.$title.map { _ in () })
                        .merge(with: tab.$groupID.map { _ in () })
                        .eraseToAnyPublisher()
                })
                .eraseToAnyPublisher()
            }
            .switchToLatest()
            .eraseToAnyPublisher()

        Publishers.MergeMany([
            $tabs.map { _ in () }.eraseToAnyPublisher(),
            $activeTabID.map { _ in () }.eraseToAnyPublisher(),
            $groups.map { _ in () }.eraseToAnyPublisher(),
            tabChanges
        ])
        .debounce(for: .milliseconds(800), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.saveSession() }
        .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification))
            .sink { [weak self] _ in self?.saveSession() }
            .store(in: &cancellables)
    }
}
