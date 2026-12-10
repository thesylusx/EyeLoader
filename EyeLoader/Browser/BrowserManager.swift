import SwiftUI
import Combine
import WebKit

final class BrowserManager: ObservableObject {
    @Published private(set) var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID?
    /// A tapped .user.js link that waits for the install prompt (shown by RootView).
    @Published var pendingUserScriptURL: URL?

    let history: HistoryStore
    let userScripts: UserScriptStore
    private var cancellables = Set<AnyCancellable>()

    init(history: HistoryStore, userScripts: UserScriptStore) {
        self.history = history
        self.userScripts = userScripts

        // Scripts or the master switch changed: refresh every open tab (applies from the next page load).
        Publishers.CombineLatest(userScripts.$scripts, userScripts.$enabled)
            .dropFirst()
            .sink { [weak self] scripts, enabled in
                let compiled = UserScriptCompiler.compile(scripts, enabled: enabled)
                self?.tabs.forEach { $0.setUserScripts(compiled) }
            }
            .store(in: &cancellables)

        newTab()
    }

    var activeTab: BrowserTab? {
        tabs.first { $0.id == activeTabID }
    }

    /// `parent` = the tab that opened this one (popup / target=_blank). Back on its first page closes it
    /// and returns to the parent.
    @discardableResult
    func newTab(url: URL? = nil, parent: BrowserTab? = nil) -> BrowserTab {
        let tab = BrowserTab()
        tab.parentID = parent?.id
        tab.setUserScripts(userScripts.compiled)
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
        activeTabID = tab.id
        if let url = url {
            tab.load(url)
        }
        return tab
    }

    func select(_ tab: BrowserTab) {
        activeTabID = tab.id
    }

    func closeTab(_ tab: BrowserTab) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let wasActive = tab.id == activeTabID
        let parentID = tab.parentID
        if !tab.handedOffDownload {
            tab.webView.stopLoading()
        }
        tabs.remove(at: index)

        if tabs.isEmpty {
            newTab()
        } else if wasActive {
            if let pid = parentID, tabs.contains(where: { $0.id == pid }) {
                activeTabID = pid
            } else {
                activeTabID = tabs[min(index, tabs.count - 1)].id
            }
        }
    }

    func closeAll() {
        tabs.forEach { $0.webView.stopLoading() }
        tabs.removeAll()
        newTab()
    }
}
