# EyeLoader Changelog

Format: `## vX.Y.Z - date`, then Added / Fixed / Known limitations.
The release workflow copies the matching section into the GitHub Release notes and uses the TOP version here as the base of the automatic tag (`v<version>-r<run number>`).

## Unreleased — Download reliability source port (2026-12-25)

### Improved (three source files ported to fix/tab-switcher-stable-layout; build/device verification pending)
- Normal URLSession Pause now suspends existing background tasks instead of cancelling them in an attempt to obtain resume data. Resume reattaches to suspended tasks and recreates missing unfinished parts safely.
- Added strong ETag / Last-Modified validators with If-Range, exact Content-Range checks, validator consistency checks, HTTP 416 / ignored-Range fallback handling, part-file size validation, unique task identities and orphan artifact cleanup.
- Kept WebKit page-download resume data tied to its originating WKWebView, bounded retention, and stale temp cleanup at startup.
- Ported files: DownloadModels.swift, DownloadManager.swift, WebDownloadHandler.swift. No branch-wide merge.

### Verification status
- Public DownloadManager API signatures reviewed against the target UI branch.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone Pause/Resume, interruption, relaunch, range integrity, WebKit one-time links and cleanup: PENDING.

## Unreleased — Library presentation consistency (2026-12-25)

### Improved (source committed on `fix/tab-switcher-stable-layout`; build/device verification pending)
- Library search-field and bookmark/history row spacing now use shared Theme tokens.
- Search, navigation, context menus, deletion and download-list behavior are unchanged.

### Verification status
- Source diff reviewed; only `LibraryView.swift` changed in this batch.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone Light/Dark, keyboard/focus, search, context menus, swipe-to-delete and Dynamic Type: PENDING.

## Unreleased — Settings Hub spacing consistency (2026-12-25)

### Improved (source committed on `fix/tab-switcher-stable-layout`; build/device verification pending)
- Settings brand card and navigation-row spacing now use shared NovaSurf Theme spacing tokens.
- Settings navigation order, labels, destinations, icon sizes and brand colors are unchanged.

### Verification status
- Source diff reviewed; only `SettingsView.swift` changed in this batch.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone Light/Dark, Dynamic Type, scrolling and navigation: PENDING.

## Unreleased — Address Bar theme consistency (2026-12-25)

### Improved (source committed on `fix/tab-switcher-stable-layout`; build/device verification pending)
- Address-field and Cancel-action text now use shared Dynamic Type typography; the media-count badge uses the shared micro style.
- Common field and suggestion-card insets now use shared Theme spacing.
- Fixed lock/reload/media glyph sizes, field height, focus, suggestions, gestures and navigation behavior are unchanged.

### Verification status
- Source diff reviewed; only `AddressBar.swift` changed in this batch.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone keyboard/focus, suggestions, media sheet, gestures, Light/Dark and Dynamic Type: PENDING.

## Unreleased — Browser Menu theme consistency (2026-12-25)

### Improved (source committed on `fix/tab-switcher-stable-layout`; build/device verification pending)
- Browser Menu tile labels and badges now use shared Dynamic Type typography tokens.
- Grid, sheet insets, library rows and script-command spacing now use shared NovaSurf spacing tokens.
- Fixed icon glyph sizes, 44 pt New Tab control, 48 pt tile icon area, menu action order and browser behavior are unchanged.

### Verification status
- Source diff reviewed; only `BrowserMenuSheet.swift` changed in this batch.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone Light/Dark, Dynamic Type, menu scrolling, touch targets and script commands: PENDING.

## Unreleased — Customised Sites overview (2026-12-25)

### Added (source committed on `fix/tab-switcher-stable-layout`; build/device verification pending)
- Added a Settings hub entry and a sorted overview combining per-site display/protection overrides with ad-blocking exemptions.
- Each domain shows its configured overrides and has a reset action that clears both the SiteSettings record and its ad-block exemption.
- Individual settings continue to be edited from the browser's Menu > Site sheet. Existing persistence keys and data formats are unchanged.

### Verification status
- Source implementation and existing storage APIs reviewed.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone tests: PENDING (empty state, mixed settings, allowed-only domains, reset and persistence, Light/Dark, Dynamic Type).

## Unreleased — Premium Player/UI batch (2026-12-21)

### Added / Improved (source committed on `feat/ui-ux-premium`; build and device verification pending)
- Player opens portrait-first, provides an in-player Portrait/Landscape toggle, and requests restoration of the orientation shape present when the player opened.
- A downward swipe beginning in the center zone dismisses the player; left/right side zones remain assigned to brightness/volume adjustment. Existing seek bar, drag-to-seek, ±10 s controls, double-tap seeking, playback speed, and external SRT/WebVTT subtitle support remain in the Player implementation.
- Source commit: `bc0fb0f076daeedd97db01edf7e70a5b3977bcd2` (only `EyeLoader/Player/MediaPlayerView.swift`, +133/−37).

### Verification status
- Source diff and branch head verified.
- XcodeGen / Xcode Release build: NOT VERIFIED.
- iPhone device tests: PENDING, including orientation restoration, center/side gesture boundaries, cancelled drags, seek controls, subtitles, and playback continuity.

## Unreleased — development batch (2026-12-20)

### Fixed / Improved (pushed to `fix/webkit-download-resume`; build and device verification pending)
- Page-triggered WebKit downloads capture optional WKDownload resume data on explicit Pause and recoverable delegate failures, store it separately from items.json, and retry through the originating WKWebView using resumeDownload(fromResumeData:).
- Retain at most three originating WebViews for resumable page downloads to bound memory. Remove resume state and temporary files when a row is removed, a transfer completes, or WebKit cannot provide resume data.
- Preserve the original expected entity size across resumed responses; each attempt receives a unique temporary destination. HLS remains on its existing page/video-list flow, and normal URLSession multipart code is unchanged.
- If WebKit cannot resume, Retry falls back to a new URLSession request with an explicit limitation for one-time, cookie-bound, or POST-only URLs. WebKit resume is not promised after app process termination/relaunch.
- Added the master roadmap and chronological work log; synchronized project status, feature checklist, changelog, notes, and source map.

### Verification status
- Swift frontend syntax parse: passed for all Swift source files.
- XcodeGen / Xcode Release build: pending macOS GitHub Actions.
- iPhone Airplane Mode, Pause/Resume, repeated interruption, Remove, relaunch, and final-file integrity tests: pending.

## v0.3.3 - 2026-12-11

### Added / Changed
- Multi-stream HLS selector (2026-12-12): when a page plays several HLS (.m3u8) streams - for example a short pre-roll ad and then the real video - the video & audio sheet now shows one section per stream, titled "Stream N · length" (N = order found on the page), longest first, with that stream's qualities (best first) and separate audio inside. With at least two known lengths, a stream of 90 s or less that is under a third of the longest is tagged "Short clip · probably an ad" and the longest is tagged "Longest · likely the main video". A hint line at the top explains it. Pages with one stream (or none) look exactly as before. The length of a master-list stream is read from one quality's playlist (shows "checking length…" first). When several streams exist the saved file name gets the stream number ("Title - 720p (stream 2).ts"). A quality playlist the player loaded before its master list is merged into that master instead of showing as an extra stream, and subtitle playlists (.vtt / .webvtt / .srt) are no longer listed. Only `Browser/MediaDetector.swift` and `Browser/MediaSheet.swift` changed; the HLS downloader, download engine, notifications and live strip are untouched. No clipboard use, no new target or entitlement.
- Pop-up / ad-redirect guard and ad / cookie banner cleanup (2026-12-12): Settings > Privacy & Data > "Pop-ups & banners" has two switches (both on by default, applied from the next page load). Pop-ups: a page may call `window.open` only within about 1.5 s of a real tap, once per tap, and a tap on a non-link area cannot open another site or a blank window (same-site targets and sign-in / payment / share sites are always allowed; tapped `target=_blank` links work as before). An ad iframe that sends the whole tab to another site without any tap in the last 3 s is cancelled with the toast "Blocked an ad redirect"; redirects by the page itself (shortener countdowns, sign-in callbacks, payment returns) are never blocked. Cleanup: well-known cookie / consent bars and Google / DoubleClick / pop-ad network slots are hidden with CSS, and a page scroll lock left behind by a hidden bar is released. Nothing is clicked and no cookie or storage is touched, so logins stay. New `Browser/PageGuard.swift`; edits in `Browser/BrowserTab.swift`, `Browser/BrowserSettings.swift`, `Views/SettingsPages.swift`. Reset Settings resets both switches.
- Userscripts engine v2 (2026-12-12), so Tampermonkey-style scripts such as SimpCity Media Assistant can run reliably:
  - Matching: `@match` / `@include` / `@exclude` / `@exclude-match` now understand real match patterns (`*://*.site.com/*` matches the site and all subdomains, scheme `*` = http + https, wildcards in host and path, optional port and #fragment), plain globs (`*site.com*`, `http*://x.com/*`), `/regex/flags` and `<all_urls>`.
  - Timing: `@run-at document-start`, `document-body` (starts early and waits for `<body>`), `document-end` and `document-idle` (default). `@noframes` keeps a script in the top page; without it a script also runs in every iframe whose address matches.
  - GM_ API through a native bridge (`Library/UserScriptBridge.swift`): `GM_getValue`, `GM_setValue`, `GM_deleteValue`, `GM_listValues`, `GM_addValueChangeListener` / `GM_removeValueChangeListener` (values live in Swift storage, shared by all pages and tabs, changes are pushed to other open tabs); `GM_xmlhttpRequest` runs on a native URLSession, so cross-origin requests work without CORS blocks (method, headers, body incl. FormData / Blob, cookies of the target site, `anonymous`, basic auth, timeout, abort, responseType text / json / arraybuffer / blob / document, `@connect` list enforced when the script declares one); `GM_download` sends the file to EyeLoader's own download engine (shows up in Downloads, referer from the page); `GM_openInTab` opens a new tab (foreground or background); `GM_registerMenuCommand` / `GM_unregisterMenuCommand` list the commands under "Script commands" in the browser menu while that page is open; `GM_addStyle`, `GM_log`, `GM_info`, `unsafeWindow` and promise-style `GM.getValue` / `GM.setValue` / `GM.xmlHttpRequest` / ... are provided too.
  - `@require` files are downloaded after install / edit and run before the script.
  - The user's code now only sees the GM_ names (the wrapper's own helpers are hidden), and every bridge message needs the script id plus a random per-launch token. No widget extension, entitlement or clipboard code was added, so the unsigned IPA build stays as safe as before.
  - Files: `Library/UserScripts.swift` (rewritten, same public API), new `Library/UserScriptBridge.swift`, edits in `Browser/BrowserManager.swift` and `Browser/BrowserMenuSheet.swift`.
- Address bar suggestions (2026-12-12): while you type in the address bar, matching bookmarks and history pages are listed directly above the field (star = bookmark, clock = history; up to 6, bookmarks first, the same page only once). Every typed word has to appear in the title or the address, and address / title prefix matches come first. Tap a row to open the page right away; the arrow on the right copies that address into the field so you can edit it. Nothing is listed until you change the prefilled current address, and Go, Cancel and the clear button work as before. Uses the existing history and bookmark stores only; no clipboard use, no new target or entitlement, so the unsigned IPA build is as safe as before. New `Browser/AddressSuggestions.swift`; `Browser/AddressBar.swift` changed.
- Local download notifications: when a download finishes or fails while EyeLoader is not on screen, a notification appears ("Download finished" with name and size / "Download failed" with the reason). Covers normal, page-click and HLS downloads; a download you cancel yourself stays silent. Switch in Settings > Downloads > Notifications (default on). iOS asks for permission the first time a download starts; if it was denied, the section shows an "Allow Notifications in iOS Settings" button. Implemented in the new `Downloads/DownloadActivity.swift` by watching the download list, so the download engine itself did not change. No widget extension or entitlement, so the unsigned IPA build stays as safe as before.
- Clean live progress: while anything downloads, a small capsule above the bottom bar shows the number of downloads, the combined percent, the smoothed speed and the time left, with a thin progress line; tap opens the Downloads list. It slides away when the last download ends. The bottom-bar Downloads icon (ring + badge) and the per-row speed / ETA stay.
- Reset Settings now also resets the notification switch.
- Tabs view is now bottom-up for thumb reach: the top navigation bar is gone; a floating bar at the bottom holds `...` (Close All Tabs), the tab count ("N Tabs"), `+` (new tab) and `Done`, all with 44 pt tap targets. The cards are pinned to the bottom of the screen (newest row nearest the thumb) and the list scrolls to the active tab when it opens. Swipe right-to-left to close a card and the ~0.32 s motion are unchanged. Only `TabSwitcherView.swift` changed.
- Settings hub with section pages and in-page video / HLS detection with the quality sheet are part of this version too; see `docs/MASTER_CHECKLIST.md` (sections A and C) for the full list and limits.

### Known limitations
- Not compiled locally; the first CI run (covers v0.3.1 + v0.3.2 + v0.3.3 code) may show compile errors. The previous CI attempt failed with a temporary GitHub runner error before building anything.
- Live Activity / Dynamic Island is intentionally not built (needs a widget extension target, which would risk the unsigned build).
- Notifications are posted only while the app process is alive (foreground, the short background time iOS grants, or when iOS wakes the app for the background download session). Tapping a notification just opens the app; no badge count.
- The live strip makes the page area about 36 pt shorter while a download runs.
- Address suggestions: the list pushes the page area up while it is visible (up to 6 rows); the start page's own search bar has no suggestions yet; history rows exist only while "save history" is on and are limited to the saved 500 entries.
- Userscripts v2: GM values are answered from a snapshot taken when the script is compiled (the writing page sees its own change at once, other tabs get it as a change event and on their next page load); change events reach the main frame of other tabs only; GM_xmlhttpRequest delivers onload / onprogress once at the end (no streaming progress, no `redirect` option) and `@connect` is only enforced when the header lists hosts (no permission prompt); GM_download calls `onload` when the file is queued, not when it is finished, and cannot take `blob:` / `data:` addresses; GM_openInTab returns a stub whose `close()` does nothing; `GM_setClipboard` and `GM_notification` only log a warning; `@resource` / `GM_getResourceText` / `@grant` enforcement are not implemented; `@require` files arrive in the background after install, so the very first run may miss them; scripts run in the page world, so a hostile page that tampers with built-ins early could in theory observe the bridge token.
- Pop-up guard / banner cleanup: heuristic. A pop-up from a tapped LINK (`<a target=_blank>`) still opens (real ad rule lists belong to M5); a non-link element that opens another site from a tap is blocked silently unless the target is same-site or a sign-in / payment / share site; pages may show an "allow pop-ups" hint when `window.open` returns null. A banner with an unusual id / class stays visible, and a hidden banner records no consent choice, so some sites show it again on the next visit.
- Multi-stream HLS: only streams the page loads as visible .m3u8 addresses can be listed (blob: / MediaSource / DRM players stay hidden); the ad / main hint is a length guess (short clip = 90 s or less and under a third of the longest), so check the length in the stream title; server-side stitched ads inside the main playlist cannot be separated; a stream whose length cannot be read shows "length unknown".

## v0.3.2 - 2026-12-11

### Added (batch 2/2: browser menu, thumb reach, settings, userscripts, download animation)
- Bottom-up layout: the address / search field now sits at the BOTTOM, directly above the bottom bar. While you type, the bottom bar hides so the field rides on the keyboard.
- Bottom bar is now: Back, Forward, Home, Downloads, Tabs, Menu (⋯). Star and Library moved into the menu.
- Aloha-style browser menu (bottom sheet with a tile grid): Find on page (native Safari-style find bar), Desktop site toggle (per tab, reloads the page), Dark page toggle (force-dark filter, per tab), Bookmark / Bookmarked, Bookmarks, History, Downloads (with active count), New Tab, Share, Scripts on/off, Settings, Clear Data (history / cookies & site data / everything, with confirmation).
- Downloads icon in the bottom bar: plain icon when idle; while downloads run it shows a progress ring (combined progress) and a count badge.
- Fly-to-downloads animation: when a new download really starts, a purple disc flies from the tap position (or screen middle) to the Downloads icon, which then bumps. Empty junk entries never trigger it.
- Richer Settings: Browser (search engine, desktop sites by default, save browsing history), Privacy (clear history, clear cookies & site data), Downloads (clipboard detection, block automatic downloads, downloaded files size, open the folder in Files, clear finished list, delete all downloaded files), Userscripts (master switch + manager).
- Userscripts (Tampermonkey-style, WKUserScript): add by pasting code, from a link, or by tapping a `.user.js` link in the browser (install prompt). Per-script enable switch, edit, delete, master switch. Understands @name, @match, @include, @exclude, @exclude-match, @run-at document-start. Helpers: GM_addStyle, GM_getValue / GM_setValue / GM_deleteValue (per site), GM_log, unsafeWindow. (Replaced by the Userscripts engine v2 in v0.3.3.)
- Calmer motion: start page <-> web page, error page, progress bar, tab switch (cross-fade), toast, address / bottom bar show-hide, theme switch and tab-card close all use the shared ~0.32 s ease / soft spring from `Motion`. Swipe right-to-left to close a tab card in the tab overview still works; the card now finishes sliding out before it is removed.

### Added (batch 1/2, commit 76fed42)
- Unprompted downloads are blocked: a page download only starts shortly after a tap / typed address; otherwise a "Blocked an automatic download" toast appears. Zero-byte responses and downloads that end without data are dropped, so no `0 KB` entries stay in the list.
- Live speed and time left on active downloads (Downloads list).
- Swipe right-to-left on a tab card to close it.
- App icon pipeline: put a PNG at `AppIcon/icon.png`; the workflow turns it into the 1024 px app icon (alpha removed). See `AppIcon/README.md`.
- Release workflow runs only by hand (`workflow_dispatch`) with an optional `version`; it creates the tag and the GitHub Release with the unsigned IPA itself.
- Shared animation timings in `Theme/Motion.swift`.

### Known limitations
- Not compiled locally; the first CI run may show compile errors.
- Dark page is a force-dark CSS filter (colors inverted, images / video re-inverted), not each site's own dark theme; some pages look odd. App Light / Dark does not change it.
- Desktop site uses WebKit's desktop content mode (Mac user agent + desktop viewport); some sites still decide by themselves.
- Userscripts (v0.3.2 engine, replaced in v0.3.3): ran only in the main frame and applied from the next page load; GM_xmlhttpRequest and the other GM_ APIs were not available. A script without @match runs on every page.
- Find on page needs a loaded web page (disabled on the start page).
- The fly animation starts from the last tap on the page; downloads started from pasted / clipboard links start from the screen middle.
- "Open Downloads Folder in Files" uses the `shareddocuments://` link; if Files opens elsewhere, go to On My iPhone > EyeLoader > Downloads.
- Everything from v0.3.1 below still applies (page-click downloads are single-stream and cannot be paused, etc.).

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

### Verified
- Tag build succeeded, IPA signed manually and installed on iPhone 14 Pro Max; theme switcher and Settings work.

## Unreleased — Start Page and Bottom Bar theme consistency (2026-12-25)

### Improved (source committed; build/device verification pending)
- Start Page common spacing and search/shortcut typography now use shared Theme tokens; local search suggestions, shortcut actions, wallpaper contrast and fixed control geometry are preserved.
- Bottom Bar tab-count typography and pill inset now use shared Theme tokens; navigation actions, long-press new tab, download live strip and touch geometry are preserved.
