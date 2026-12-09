# EyeLoader Changelog

Format: `## vX.Y.Z - date`, then Added / Fixed / Known limitations.
The release workflow copies the matching section into the GitHub Release notes.

## v0.3.1 - 2026-12-09

### Fixed
- APK / attachment downloads from sites like Rexdl and LiteAPK: downloads started by a click on a page are now handled by WebKit itself (same request, cookies, referer, one-time link), then saved into Documents/Downloads and shown in the Downloads list. Also covers `<a download>` links and downloads opened in popup tabs.
- Popup / ad tabs: a tab opened by another tab remembers its opener. Back on its first page closes it and returns to the opener; Back stays enabled on such tabs.
- Left-edge swipe (left to right) closes a popup tab with no page history and returns to the opener; with page history the normal swipe-back is unchanged.
- Closing a popup tab now returns to the opener tab instead of a neighbouring tab.
- A popup tab that only redirected into a download closes itself.
- Older v0.3.0 download lists still load (new `isWeb` field is optional).

### Known limitations
- Page-click downloads are single-stream, cannot be paused (Pause cancels, Retry restarts through the own engine) and are shown as failed with Retry if the app is killed mid-download.
- Not compiled locally; first CI run may show compile errors.
- Exact error text from the APK sites was not captured; if an APK still fails, send the message or a screenshot.
- Popups are separate tabs, not real child windows (window.opener is not preserved); popup blocking belongs to M5.
- Video preview still uses the Quick Look sheet; the custom player is M4.

## v0.3.0 - 2026-12-09

### Added (M3 Download Engine)
- Background download engine (single background URLSession): keeps downloading when the app is suspended and recovers after the app is killed / relaunched.
- Multi-part ranged downloads (2-4 parallel parts) with automatic single-stream fallback when the server ignores Range requests; max 3 files at once, the rest queue.
- Strict integrity checks: every part, the merged file and the HTTP status are verified; retries with backoff, clean re-download after a failed merge. No format conversion (MP4 stays MP4).
- Any file type: main-frame responses the web view cannot display (zip, apk, octet-stream, ...) or marked as attachments are downloaded instead of shown.
- Downloads tab in the Library sheet (progress, pause / resume / retry, Quick Look preview, share, copy link, delete) and a Downloads button on the start page; add a download by pasting a direct link.
- Offline library: finished files live in Documents/Downloads and appear in the Files app (On My iPhone > EyeLoader > Downloads).
- Clipboard link detection: copy a file link, open the app, get a Download prompt (toggle in Settings > Downloads).
- Top banner for "download added / saved / failed".

### Verified on device (owner)
- Clipboard detection (fdown.net HD link), pasted direct link downloads and plays, pause / resume, background download.

### Known limitations
- APK downloads from page buttons failed on some sites (fixed in v0.3.1).
- blob: / JavaScript-generated links, sub-frame downloads and long-press "Download Link" are not hooked yet (video detection arrives with M4).
- Clipboard detection reads the pasteboard on app activation, so iOS may show its "Allow Paste" prompt; it can be turned off in Settings.
- .m3u8 links are not offered from the clipboard (HLS handling belongs to M4).
- Open tabs are not restored after the app is killed.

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
- Not in the reference design on purpose: live crypto cards, news feed, AI button, camera/mic search, services grid (no data source / not in required features).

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
