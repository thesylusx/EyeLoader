# Tab Management Development Progress

Product: NovaSurf (repository: EyeLoader)
Working branch: `feat/advanced-tab-management`

## Batch 001 — Duplicate and Recently Closed Tabs

Status: implemented in source; full iOS build and real-device verification pending.

### Changes
- Added `RecentlyClosedTab` snapshots containing URL, title, home-page state, and close time.
- Added persistent Recently Closed storage using the existing `Persistence` helper.
- Retains the 20 most recently closed tabs.
- Added `BrowserManager.duplicateTab(_:)`. It opens the same current HTTP(S) URL in a new tab; it intentionally does not clone WebKit back/forward history, form state, or in-page playback state.
- Added `BrowserManager.restoreRecentlyClosed(_:)` for restoring the newest or a selected closed tab.
- Closing a tab records a lightweight snapshot; it does not retain the old WKWebView.
- Added Tab Switcher menu actions for Duplicate Active Tab, Undo Close Tab, and Recently Closed.
- Close All remains separate and does not populate Recently Closed with every tab.

### Compatibility and safety
- Existing saved-session model and its decoding format are unchanged.
- New Recently Closed data uses a separate UserDefaults key, so existing session data is not migrated or rewritten.
- Only HTTP(S) URLs are restored as page URLs. Tabs without a restorable web URL reopen as a new tab.
- The existing WKWebView lifecycle, tab session restore flow, download handling, and parent-tab behavior remain unchanged.

### Validation
- GitHub source diff reviewed: only `BrowserManager.swift` and `TabSwitcherView.swift` changed for this batch.
- Isolated Swift type-check of the new snapshot and manager logic: passed.
- Full Xcode/iOS build: not run (no macOS/Xcode environment).
- Real iPhone test: pending.
- No GitHub Actions workflow or IPA build was triggered.


## Batch 002 — Tab Reordering

Status: implemented in source; forward-drop insertion correction committed; full iOS build and real-device verification pending.

### Changes
- Added native drag-and-drop reordering in the Tab Switcher using a dedicated drag handle and per-card drop delegate.
- Added menu actions to move the active tab to the beginning or end.
- Added VoiceOver actions to move an individual tab to the beginning or end.
- Reordering moves the existing BrowserTab object in the array; it does not recreate the WKWebView or change the active tab identity.
- Corrected forward-drop insertion semantics: dropping onto a card places the dragged tab before that card, accounting for the source removal shifting the target index.
- Avoids redundant array reassignment when the dragged tab is already immediately before the target.

### Validation
- Source-level walkthrough of forward and backward drop-index cases: expected final insertion indices confirmed.
- Isolated reorder logic checks previously passed for array movement, activeTabID preservation, object identity, and invalid IDs.
- Full Xcode/iOS build: not run.
- Real iPhone drag/drop, scrolling, swipe-to-close, cancellation, and VoiceOver testing: pending.
- No GitHub Actions workflow or IPA build was triggered.

## Next implementation batches

1. Tab groups, after selecting one authoritative membership model (avoid storing membership redundantly in both tabs and groups).
2. Backward-compatible session model extensions only when a feature requires them; any new non-optional Codable fields need explicit migration/default decoding.
3. Grid/list switcher and preview improvements, with real-device performance checks.

Memory-based WKWebView suspension remains deferred because removing or hiding WKWebViews is not a reliable public suspension mechanism and may disrupt page state.
