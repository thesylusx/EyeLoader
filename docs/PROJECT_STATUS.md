# EyeLoader - Project Status

Updated: 2026-12-15. Base: `main`. Detailed history lives in `CHANGELOG.md`, file map in `PROJECT_MAP.md`.

## Done and owner-confirmed (combined build green, everything works, 2026-12-14/15)
- M1 Foundation, M2 Browser Core, M3 Download Engine
- v0.3.x: Settings hub + Toolbox, video detection + quality sheet, HLS (multi-stream), notifications + live strip, Tabs view, address bar suggestions, Userscripts engine v2, pop-up / ad-redirect guard + banner cleanup, Custom Media Player (Now Playing, remembered position), cleaner start page, tab restore, Retry / resumeData check
- Ad blocker v2: downloadable lists (EasyList, OISD Small, EasyPrivacy, own https URLs), third-party-only list rules, ad-slot hiding, weekly update, basic-list fallback (`AdFilterLists.swift`, `AdBlocker.swift`, `AdBlockSettingsPage.swift`)
- Link long-press menu: Open in New Tab, Download Link, Copy Link, Download Image (`LinkMenu.swift`)
- Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset (`SiteSettings.swift`, `SiteSettingsSheet.swift`)

## Done in code, NOT built / device-tested yet
- Tab gestures: address bar (not typing) swipe right-to-left = previous tab, left-to-right = new tab; long-press on the address text = Copy Link / Share / Paste & Go; long-press on the tab-count button = new tab. Files: `Browser/TabGestures.swift`, `AddressBar.swift`, `BrowserBottomBar.swift`. Swipe needs > 60 pt, mostly horizontal; on the first tab right-to-left does nothing.
- Page tools (110dc14): menu tiles "PDF" (whole page, one continuous PDF page, `createPDF`) and "Screenshot" (visible area, PNG, `takeSnapshot`, screen-scale sharp). New `Browser/PageTools.swift`; tiles added in `BrowserMenuSheet.swift` (enabled on web pages only). Output goes through `DownloadManager.webBegin / webNamed / webFinished`, so the file lands in Documents/Downloads, shows in the Downloads list + Files app, name = "<page title> yyyyMMdd-HHmmss.pdf|png". No engine change.
  - Limits: screenshot = visible part only (full-page image not possible with WKWebView snapshots without resizing the view); video / DRM areas can come out black; very long pages give a very tall PDF page.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (owner order of work, ONE item per turn)
1. ~~Page tools~~ (in code, see above)
2. Start page search suggestions (address bar already has them).
3. Overview list of customised sites in Settings (per-site settings).
4. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename + auto-resume on network drop; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first).

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open; first compile of a big list can take a minute (cached afterwards).
- Long-press image menu: main frame only; no-extension image saved as .jpg.
- Page tools rows are "web" rows: a failed/removed one cannot be retried from the list (just save again from the menu).

## Exact next step
Owner: run ONE combined build and test (a) tab gestures, (b) Page tools: open any page > menu > PDF and Screenshot, check both appear in Downloads and open in Quick Look / Files. Then backlog item 2 (start page search suggestions). CHANGELOG / PROJECT_MAP entries for tab gestures + Page tools are still to be added with that build commit.
