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

    @discardableResult
    func newTab(url: URL? = nil) -> BrowserTab {
        let tab = BrowserTab()
        tab.onVisit = { [weak self] title, url in
            self?.history.add(title: title, url: url)
        }
        tab.onOpenInNewTab = { [weak self] request in
            guard let self = self, let target = request.url else { return }
            self.newTab(url: target)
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
        tab.webView.stopLoading()
        tabs.remove(at: index)

        if tabs.isEmpty {
            newTab()
        } else if wasActive {
            activeTabID = tabs[min(index, tabs.count - 1)].id
        }
    }

    func closeAll() {
        tabs.forEach { $0.webView.stopLoading() }
        tabs.removeAll()
        newTab()
    }
}
