# EyeLoader Changelog

Format: `## vX.Y.Z - date`, then Added / Fixed / Known limitations.
The release workflow copies the matching section into the GitHub Release notes.

## v0.2.1 - 2026-12-09

### Added / Changed (M2 + reference-design restyle)
- New purple design language (accent, deep dark surfaces, floating bottom pill) following the owner's reference screenshots.
- Start page redesign: wallpaper hero (default purple gradient, or a custom photo from Settings > Start Page), logo block, big rounded search bar with purple outline, History / Bookmarks quick buttons, shortcut grid with real site icons (favicon service, letter fallback) and an Add tile (title + address).
- Address bar is hidden on the start page; theme switcher + settings sit top-right of the start page.
- Floating bottom navigation pill (back, forward, home, star, library, tabs).
- Library can open directly on History or Bookmarks.
- Settings: Start Page section (choose / reset wallpaper, reset shortcuts).

### Includes everything from v0.2.0 (M2 Browser Core)
- WKWebView browser with per-tab state, address/search bar (Google / DuckDuckGo / Bing), tabs + tab switcher, target=_blank -> new tab, bookmarks, history, progress bar, error page, tel:/mailto:/app links handed to iOS.

### Known limitations
- Open tabs are not restored after the app is killed.
- Files the web view cannot display are not downloaded yet (download engine = M3). Downloads quick button comes with M3.
- Not in the reference design on purpose: live crypto cards, news feed, AI button, camera/mic search, services grid (no data source / not in required features).
- Not compiled locally; first CI run may show compile errors.

## v0.2.0 - 2026-12-09 (not tagged separately; merged into v0.2.1)

M2 Browser Core code, see v0.2.1.

## v0.1.0 - 2026-12-09

### Added
- Project foundation: XcodeGen `project.yml`, unsigned IPA workflow (release tags `v*`).
- SwiftUI app shell with top bar.
- Theme system: Light / Dark / System, one-tap switcher (tap = cycle, long-press = bottom sheet), also in Settings.
- Settings screen (Appearance, About).
- Background audio mode declared in Info.plist (used from M4).

### Verified
- Tag build succeeded, IPA signed manually and installed on iPhone 14 Pro Max; theme switcher and Settings work.
