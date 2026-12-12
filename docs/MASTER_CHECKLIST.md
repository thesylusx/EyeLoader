# EyeLoader - Master Browser Feature & Requirement Checklist

Base: `main` (v0.3.3 code complete). Updated: 2026-12-12 (Priority #1, #2 and #3 code written, Tabs view bottom-up, address bar history / bookmark suggestions, Userscripts engine v2; awaiting the combined CI build; the last CI run hit a temporary GitHub runner error before building, so nothing is compiled yet).
Tags: `[DONE / ALREADY IMPLEMENTED]` or `[PENDING]`. "device-untested" = code finished, not yet compiled in CI / verified on the phone.
Owner rules: real practical features only (no bare skeleton shells); clipboard auto-detection is NOT extended (manual paste is fine; the existing Settings toggle stays); do not risk the unsigned GitHub Actions IPA build (no widget extensions).

## A. Settings screen (Aloha-style) - PRIORITY #1
- [DONE / ALREADY IMPLEMENTED] Flat Settings sheet (v0.3.2), now replaced by the hub below
- [DONE / ALREADY IMPLEMENTED] Settings hub with section pages: General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About - device-untested (`SettingsView.swift`, `SettingsPages.swift`)
- [DONE / ALREADY IMPLEMENTED] General page: theme (Light / Dark / System), search engine, desktop sites by default - device-untested
- [DONE / ALREADY IMPLEMENTED] Start Page page: custom wallpaper, reset wallpaper, reset shortcuts
- [DONE / ALREADY IMPLEMENTED] Player & Media page: detect videos switch, autoplay, Picture in Picture, AirPlay (read per new tab via `BrowserSettings.configureMedia`) - device-untested
- [DONE / ALREADY IMPLEMENTED] Privacy & Data page: save-history switch, clear history, cookies, cache, all site data, history + site data (confirmations) - device-untested
- [DONE / ALREADY IMPLEMENTED] Downloads page: clipboard toggle, block automatic downloads, files size, open in Files, clear finished list, delete all files
- [DONE / ALREADY IMPLEMENTED] Userscripts page: master switch + manager (add / edit / delete / toggle), install from link or .user.js tap
- [DONE / ALREADY IMPLEMENTED] About page: version + Reset Settings - device-untested
- [DONE / ALREADY IMPLEMENTED] Notifications toggle in Downloads page (`DownloadNotificationsSection`, shows an "Allow in iOS Settings" button when iOS permission is denied) - device-untested

## B. Browser core
- [DONE / ALREADY IMPLEMENTED] WKWebView tabs, tab switcher, address / search bar, history, bookmarks, error page, progress bar
- [DONE / ALREADY IMPLEMENTED] Popup tabs with parent tracking, left-edge swipe back
- [DONE / ALREADY IMPLEMENTED] Desktop site, force-dark page, find on page, userscript injection
- [DONE / ALREADY IMPLEMENTED] Address bar suggestions (2026-12-12): while typing, matching bookmarks and history pages (max 6, bookmarks first, de-duplicated, every typed word must match title or address) are listed above the field; tap a row opens the page, the arrow on the right copies the address into the field; nothing shows until the text differs from the prefilled current address; submit / Cancel / existing behavior unchanged; no clipboard use, no new targets - device-untested (`AddressSuggestions.swift` new, `AddressBar.swift`). The start page's own search bar does not show suggestions yet.
- [DONE / ALREADY IMPLEMENTED] Userscripts engine v2 (2026-12-12) - device-untested (`UserScripts.swift` rewritten, `UserScriptBridge.swift` new, small edits in `BrowserManager.swift` and `BrowserMenuSheet.swift`; `BrowserTab.swift` untouched):
  - `@match` / `@include` / `@exclude` / `@exclude-match`: real match patterns (`*://*.site.com/*` = the site and every subdomain, scheme `*` = http + https, `*` wildcards in host and path, optional port / #fragment), plain globs (`*site.com*`), `/regex/flags`, `<all_urls>`
  - `@run-at`: `document-start`, `document-body` (start, waits for `<body>`), `document-end`, `document-idle` (default, runs at document end); `@noframes` (otherwise scripts run in every matching frame)
  - GM_ API: `GM_getValue` / `GM_setValue` / `GM_deleteValue` / `GM_listValues` / `GM_addValueChangeListener` (+ remove) with native storage shared by all pages and tabs (reads are instant from a snapshot, writes go to Swift, other tabs are notified); `GM_xmlhttpRequest` through a native URLSession bridge (no CORS, cookies of the target site, @connect list enforced, headers / data / FormData / Blob, responseType text / json / arraybuffer / blob / document, timeout, abort, Set-Cookie saved into the browser cookie jar); `GM_download` into EyeLoader's own download engine; `GM_openInTab` (foreground / background tab, parent kept); `GM_registerMenuCommand` / `GM_unregisterMenuCommand` (commands listed in the browser menu under "Script commands"); `GM_addStyle`, `GM_log`, `GM_info`; promise-style `GM.*` versions; `unsafeWindow`
  - `@require` files are downloaded after install / edit and run before the script
  - Not supported (stubs only warn in the console): `GM_setClipboard` (clipboard code is out of scope), `GM_notification`; no `@resource`, no `GM_getResourceText / URL`, no `@sandbox` / `@grant` enforcement
- [PENDING] Cleaner start page (no centre logo block, closer to the clean white reference) + show / hide quick links and shortcut grid toggles
- [PENDING] Restore open tabs after the app is killed

## C. Video detection & quality selection - PRIORITY #2
- [DONE / ALREADY IMPLEMENTED] Detect playable media in WKWebView while it plays: page script in every frame hooks `<video>` / `<audio>` (currentSrc, src, source tags, real videoHeight) and fetch / XHR calls to mp4 / webm / mp3 / m3u8 / mpd - device-untested (`MediaDetector.swift`)
- [DONE / ALREADY IMPLEMENTED] Address-bar download button with count badge when the page has media; Settings switch "Detect videos on pages" - device-untested
- [DONE / ALREADY IMPLEMENTED] Bottom sheet (`MediaSheet.swift`) listing Video / Audio entries with quality, format, size (HEAD), duration, host - device-untested
- [DONE / ALREADY IMPLEMENTED] HLS master playlist parsed into one entry per quality (resolution / bandwidth), separate audio renditions listed under Audio, media playlists detected (live / DRM flagged) - device-untested (`HLSPlaylist.swift`)
- [DONE / ALREADY IMPLEMENTED] Download of the chosen option: direct files through the own engine (multi-part, background); HLS through `HLSDownloader` (4 segments in parallel, AES-128 decrypt, joined into .ts or .mp4, shows up in the Downloads list with progress / speed / ETA) - device-untested
- [DONE / ALREADY IMPLEMENTED] Direct MP4 is saved as .mp4, never converted (engine rule)
- [DONE / ALREADY IMPLEMENTED] Manual paste of a direct link in Downloads
- [DONE / ALREADY IMPLEMENTED] Clipboard link detection (toggle in Settings; no further work)
- Known limits of C: HLS downloads run in the foreground (short iOS background extension only); HLS output is MPEG-TS (.ts) unless the stream is fragmented MP4; HLS video with a separate audio stream saves video and audio as two files (no muxing); DASH (.mpd), blob: / MediaSource and DRM / SAMPLE-AES streams are listed as unsupported or not detectable; Retry on a failed HLS row restarts through the normal engine and will not work - start again from the video list (fix belongs to item E).

## D. Notifications & live progress - PRIORITY #3
- [DONE / ALREADY IMPLEMENTED] Local notifications (UNUserNotificationCenter) for finished / failed downloads while the app is not on screen, toggle in Settings > Downloads (default on, permission asked at the first download); covers own engine, page-click and HLS downloads; user-cancelled downloads stay silent - device-untested (`DownloadActivity.swift`: `DownloadNotifier`)
- [DONE / ALREADY IMPLEMENTED] Clean live progress: live strip above the bottom bar while anything downloads (count, percent, smoothed speed, time left, thin progress line, tap opens Downloads) - device-untested (`DownloadActivity.swift`: `DownloadStats`, `DownloadLiveStrip`)
- [DONE / ALREADY IMPLEMENTED] Live Activity / Dynamic Island: DECIDED NOT to build (needs a widget extension target, which risks the unsigned XcodeGen / GitHub Actions IPA build); in-app live strip + bottom-bar ring replace it
- [DONE / ALREADY IMPLEMENTED] Bottom bar Downloads icon with progress ring + count badge
- [DONE / ALREADY IMPLEMENTED] Toast banner for added / saved / failed
- Known limits of D: no tap-to-open-Downloads from a notification (it just opens the app); notifications only post while the app process is alive (foreground, short background time, or woken by the background download session); no badge count.

## E. Downloads list & engine - PRIORITY #4
- [DONE / ALREADY IMPLEMENTED] Background multi-part engine, pause / resume (resume data stored on pause), recovery after relaunch, integrity checks
- [DONE / ALREADY IMPLEMENTED] Live speed + ETA per download
- [DONE / ALREADY IMPLEMENTED] Page-click (APK etc.) downloads via WebKit (device-untested)
- [PENDING] Multi-select in Downloads list: bulk Delete and Share
- [PENDING] resumeData saved / restored on background / error / reopen, clear status + Retry when a link or token is not resumable or has expired (include: HLS rows must not Retry through the file engine)

## F. Menu, thumb reach & motion
- [DONE / ALREADY IMPLEMENTED] Bottom-up layout (address bar above bottom bar)
- [DONE / ALREADY IMPLEMENTED] Aloha-style menu: find on page, desktop mode, dark page, bookmark, bookmarks, history, downloads, share, scripts switch, settings, clear data; plus a "Script commands" list when a userscript registered menu commands on the page
- [DONE / ALREADY IMPLEMENTED] App theme one-tap switcher (address bar / start page / settings)
- [DONE / ALREADY IMPLEMENTED] Download start fly-to-icon animation
- [DONE / ALREADY IMPLEMENTED] Swipe right-to-left to close a tab card
- [DONE / ALREADY IMPLEMENTED] ~0.32 s shared motion timings (`Motion`)
- [DONE / ALREADY IMPLEMENTED] Tabs view bottom-up (2026-12-11): floating bottom bar with `...` (Close All Tabs), tab count, `+`, `Done` (44 pt targets, no top nav bar); cards pinned to the bottom of the screen (newest row nearest the thumb), scrolls to the active tab on open; swipe-to-close and ~0.32 s motion kept - device-untested (`TabSwitcherView.swift`)
- [PENDING] Device test of all F items (see PROJECT_STATUS checklist)

## G. Later milestones
- [PENDING] M4 custom AVPlayer, background audio, portrait / landscape button (replaces Quick Look preview)
- [PENDING] M5 ad blocker (WKContentRuleList, popup blocking) + DNS section

## Priority Execution Order
1. Settings hub + section pages (A) - TOP PRIORITY #1 - code written, awaiting CI / device test
2. Video detection + quality sheet (C) - TOP PRIORITY #2 - code written, awaiting CI / device test
3. Local notifications + live progress (D) - HIGH PRIORITY #3 - code written, awaiting CI / device test (Live Activity skipped on purpose)
4. Downloads multi-select, resumeData / Retry status (E) - CORE COMPLETION #4 - NEXT
5. Remaining menu / animation polish check from device test (F)
6. Cleaner start page + start-page toggles, tab restore (B)
7. M4 player, then M5 ad blocker / DNS (G)

## Docs debt
- PROJECT_NOTES.md: add "Settings hub", "Video detection + HLS", "Notifications + live strip" and "Userscripts engine v2 (GM_ bridge)" sections (architecture notes live in the file headers, `PROJECT_MAP.md` and the limits above until then); PROJECT_NOTES.md was not opened in the 2026-12-12 sessions
