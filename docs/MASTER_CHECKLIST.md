# EyeLoader - Master Browser Feature & Requirement Checklist

Base: `main` @ 108bef7 (v0.3.2 code complete). Updated: 2026-12-11 (Priority #1 code written).
Tags: `[DONE / ALREADY IMPLEMENTED]` or `[PENDING]`. "device-untested" = code finished, not yet compiled in CI / verified on the phone.
Owner rules: real practical features only (no bare skeleton shells); clipboard auto-detection is NOT extended (manual paste is fine; the existing Settings toggle stays); do not risk the unsigned GitHub Actions IPA build.

## A. Settings screen (Aloha-style) - PRIORITY #1
- [DONE / ALREADY IMPLEMENTED] Flat Settings sheet (v0.3.2), now replaced by the hub below
- [DONE / ALREADY IMPLEMENTED] Settings hub with section pages: General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About - device-untested (`SettingsView.swift`, `SettingsPages.swift`)
- [DONE / ALREADY IMPLEMENTED] General page: theme (Light / Dark / System), search engine, desktop sites by default - device-untested
- [DONE / ALREADY IMPLEMENTED] Start Page page: custom wallpaper, reset wallpaper, reset shortcuts
- [DONE / ALREADY IMPLEMENTED] Player & Media page: autoplay, Picture in Picture, AirPlay (read per new tab via `BrowserSettings.configureMedia`) - device-untested
- [DONE / ALREADY IMPLEMENTED] Privacy & Data page: save-history switch, clear history, cookies, cache, all site data, history + site data (confirmations) - device-untested
- [DONE / ALREADY IMPLEMENTED] Downloads page: clipboard toggle, block automatic downloads, files size, open in Files, clear finished list, delete all files
- [DONE / ALREADY IMPLEMENTED] Userscripts page: master switch + manager (add / edit / delete / toggle), install from link or .user.js tap
- [DONE / ALREADY IMPLEMENTED] About page: version + Reset Settings - device-untested
- [PENDING] Notifications toggle in Downloads page (comes with item D)

## B. Browser core
- [DONE / ALREADY IMPLEMENTED] WKWebView tabs, tab switcher, address / search bar, history, bookmarks, error page, progress bar
- [DONE / ALREADY IMPLEMENTED] Popup tabs with parent tracking, left-edge swipe back
- [DONE / ALREADY IMPLEMENTED] Desktop site, force-dark page, find on page, userscript injection
- [PENDING] Cleaner start page (no centre logo block, closer to the clean white reference) + show / hide quick links and shortcut grid toggles
- [PENDING] Restore open tabs after the app is killed

## C. Video detection & quality selection - PRIORITY #2
- [PENDING] Detect playable media in WKWebView while it plays (video elements, currentSrc, source tags, fetch / XHR to mp4 / m3u8 / mpd)
- [PENDING] Bottom sheet listing detected streams with quality / size labels
- [PENDING] HLS master playlist: parse variants (resolution / bandwidth) so a quality can be picked
- [PENDING] Download the chosen option through the own engine
- [DONE / ALREADY IMPLEMENTED] Direct MP4 is saved as .mp4, never converted (engine rule)
- [DONE / ALREADY IMPLEMENTED] Manual paste of a direct link in Downloads
- [DONE / ALREADY IMPLEMENTED] Clipboard link detection (toggle in Settings; no further work)

## D. Notifications & live progress - PRIORITY #3
- [PENDING] Local notifications (UNUserNotificationCenter) for completed / failed downloads, toggle in Settings > Downloads
- [PENDING] Live Activity / Dynamic Island feasibility check against the unsigned XcodeGen build (needs a widget extension target; keep in-app progress if it risks the build)
- [DONE / ALREADY IMPLEMENTED] Bottom bar Downloads icon with progress ring + count badge
- [DONE / ALREADY IMPLEMENTED] Toast banner for added / saved / failed

## E. Downloads list & engine - PRIORITY #4
- [DONE / ALREADY IMPLEMENTED] Background multi-part engine, pause / resume (resume data stored on pause), recovery after relaunch, integrity checks
- [DONE / ALREADY IMPLEMENTED] Live speed + ETA per download
- [DONE / ALREADY IMPLEMENTED] Page-click (APK etc.) downloads via WebKit (device-untested)
- [PENDING] Multi-select in Downloads list: bulk Delete and Share
- [PENDING] resumeData saved / restored on background / error / reopen, clear status + Retry when a link or token is not resumable or has expired

## F. Menu, thumb reach & motion
- [DONE / ALREADY IMPLEMENTED] Bottom-up layout (address bar above bottom bar)
- [DONE / ALREADY IMPLEMENTED] Aloha-style menu: find on page, desktop mode, dark page, bookmark, bookmarks, history, downloads, share, scripts switch, settings, clear data
- [DONE / ALREADY IMPLEMENTED] App theme one-tap switcher (address bar / start page / settings)
- [DONE / ALREADY IMPLEMENTED] Download start fly-to-icon animation
- [DONE / ALREADY IMPLEMENTED] Swipe right-to-left to close a tab card
- [DONE / ALREADY IMPLEMENTED] ~0.32 s shared motion timings (`Motion`)
- [PENDING] Device test of all F items (see PROJECT_STATUS checklist)

## G. Later milestones
- [PENDING] M4 custom AVPlayer, background audio, portrait / landscape button (replaces Quick Look preview)
- [PENDING] M5 ad blocker (WKContentRuleList, popup blocking) + DNS section

## Priority Execution Order
1. Settings hub + section pages (A) - TOP PRIORITY #1 - code written, awaiting CI / device test
2. Video detection + quality sheet (C) - TOP PRIORITY #2 - NEXT
3. Local notifications, then Live Activity feasibility (D) - HIGH PRIORITY #3
4. Downloads multi-select, resumeData / Retry status (E) - CORE COMPLETION #4
5. Remaining menu / animation polish check from device test (F)
6. Cleaner start page + start-page toggles, tab restore (B)
7. M4 player, then M5 ad blocker / DNS (G)

## Docs debt (update at the end of this build batch)
- PROJECT_MAP.md: add `Views/SettingsPages.swift` (section pages) and the new hub role of `SettingsView.swift`; `BrowserSettings` now also holds media keys + `configureMedia` + `BrowserData.clearCookies / clearCache`
- CHANGELOG.md: add a new top `## v0.3.3` section before the next workflow run (top version = tag base)
