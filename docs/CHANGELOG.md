# EyeLoader Changelog

Format: `## vX.Y.Z - date`, then Added / Fixed / Known limitations.
The release workflow copies the matching section into the GitHub Release notes.

## v0.2.0 - 2026-12-09

### Added (M2 Browser Core)
- WKWebView browser with per-tab state (title, URL, progress, back/forward).
- Address/search bar: URL, bare domain, or web search (Google / DuckDuckGo / Bing, chosen in Settings). Select-all on focus, Cancel button, reload/stop.
- Bottom bar: back, forward, home (start page), bookmark star, library, tab count.
- Tabs: tab switcher grid, new/close/close-all; target=_blank and window.open open in a new tab.
- Start page with quick shortcuts grid (defaults, long-press to remove / open in new tab; add from Bookmarks).
- Bookmarks and History (Library sheet, swipe to delete, clear history), stored locally.
- Load progress bar, error page with Try Again, tel:/mailto:/app links handed to iOS.

### Known limitations
- Open tabs are not restored after the app is killed (planned later).
- Files the web view cannot display are not downloaded yet (download engine = M3).
- Start page shows letter tiles, not site favicons.
- No ad blocker yet (M5).
- First M2 build untested until the v0.2.0 tag build finishes.

## v0.1.0 - 2026-12-09

### Added
- Project foundation: XcodeGen `project.yml`, unsigned IPA workflow (release tags `v*`).
- SwiftUI app shell with top bar.
- Theme system: Light / Dark / System, one-tap switcher on the top bar (tap = cycle, long-press = bottom sheet), also in Settings.
- Settings screen (Appearance, About).
- Background audio mode declared in Info.plist (used from M4).

### Verified
- Tag build succeeded, IPA signed manually and installed on iPhone 14 Pro Max; theme switcher and Settings work.

### Known limitations
- No browser, downloads, player or ad blocker yet (M2-M5).
