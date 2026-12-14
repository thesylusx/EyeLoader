# EyeLoader - Project Status

Updated: 2026-12-15. Base: `main`. Detailed history lives in `CHANGELOG.md`, file map in `PROJECT_MAP.md`.

## Done and owner-confirmed (combined build green, everything works, 2026-12-14/15)
- M1 Foundation, M2 Browser Core, M3 Download Engine
- v0.3.x: Settings hub + Toolbox, video detection + quality sheet, HLS (multi-stream), notifications + live strip, Tabs view, address bar suggestions, Userscripts engine v2, pop-up / ad-redirect guard + banner cleanup, Custom Media Player (Now Playing, remembered position), cleaner start page, tab restore, Retry / resumeData check
- Ad blocker v2: downloadable lists (EasyList, OISD Small, EasyPrivacy, own https URLs), third-party-only list rules, ad-slot hiding, weekly update, basic-list fallback (`AdFilterLists.swift`, `AdBlocker.swift`, `AdBlockSettingsPage.swift`)
- Link long-press menu: Open in New Tab, Download Link, Copy Link, Download Image (`LinkMenu.swift`)
- Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset (`SiteSettings.swift`, `SiteSettingsSheet.swift`)

## Done in code, NOT built / device-tested yet (one combined build pending)
- Tab gestures: address bar (not typing) swipe right-to-left = previous tab, left-to-right = new tab; long-press on the address text = Copy Link / Share / Paste & Go; long-press on the tab-count button = new tab. Files: `Browser/TabGestures.swift`, `AddressBar.swift`, `BrowserBottomBar.swift`. Swipe needs > 60 pt, mostly horizontal; on the first tab right-to-left does nothing.
- Page tools (110dc14): menu tiles "PDF" (whole page, one continuous PDF page) and "Screenshot" (visible area, PNG). New `Browser/PageTools.swift`; tiles in `BrowserMenuSheet.swift`. Output goes through `DownloadManager.webBegin / webNamed / webFinished` (Downloads list + Files app), name = "<page title> yyyyMMdd-HHmmss.pdf|png". Limits: screenshot = visible part only; video / DRM areas can be black.
- Start page search suggestions (ea8a059): typing in the start page search bar lists matching bookmarks + history under it (same `AddressSuggestionEngine` as the address bar, up to 6; tap = open, arrow = copy into field). Only `Browser/StartPageView.swift` changed; local data only, no network.
- Download auto-resume on network drop (ea8a059): new `Downloads/NetworkAutoResume.swift` (NWPathMonitor, started in `EyeLoaderApp.swift`). When the connection returns, items that FAILED only for connectivity ("No internet connection." / "The connection timed out." / "The connection was lost." / "Could not reach the server.") are resumed via `DownloadManager.resume` (uses resume data), max 5 auto-resumes per item, toast "Network is back: resuming N downloads". Web (page-click) and HLS rows are skipped. Engine file itself unchanged.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (owner order of work, ONE item per turn)
1. ~~Page tools~~ (in code)
2. ~~Start page search suggestions~~ (in code)
3. Overview list of customised sites in Settings (per-site settings).
4. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first). (auto-resume on network drop: done in code)

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open; first compile of a big list can take a minute (cached afterwards).
- Long-press image menu: main frame only; no-extension image saved as .jpg.
- Page tools rows are "web" rows: a failed/removed one cannot be retried from the list (just save again from the menu).
- Auto-resume works only while the app process is alive (foreground or short background time); the background URLSession itself keeps waiting for the network on its own.

## Exact next step
Owner: run ONE combined build and test (a) tab gestures, (b) Page tools (menu > PDF / Screenshot, check Downloads + Files), (c) start page: type a bookmarked / visited site name, rows appear, tap opens, (d) turn on airplane mode mid-download, turn off, watch it resume. Then backlog item 3. CHANGELOG / PROJECT_MAP entries for all four items are still to be added with the build commit.
