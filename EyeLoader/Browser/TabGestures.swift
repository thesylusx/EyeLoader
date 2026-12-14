import SwiftUI
import UIKit

extension BrowserManager {
    /// Address bar swipe (right to left): switch to the tab before the active one.
    /// Returns false when the first tab is already active.
    @discardableResult
    func selectPreviousTab() -> Bool {
        guard let index = tabs.firstIndex(where: { $0.id == activeTabID }), index > 0 else { return false }
        select(tabs[index - 1])
        return true
    }
}
