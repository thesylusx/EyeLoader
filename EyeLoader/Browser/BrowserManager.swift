import SwiftUI

final class BrowserManager: ObservableObject {
    @Published private(set) var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID?

    let history: HistoryStore

    init(history: HistoryStore) {
        self.history = history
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
        tab.onVisit = { [weak self] title, url in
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
