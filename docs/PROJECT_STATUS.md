# EyeLoader - Project Status

Updated: 2026-12-14. Base: `main`. Detailed history lives in `CHANGELOG.md`, file map in `PROJECT_MAP.md`.

## Done (owner-confirmed 2026-12-14)
- M1 Foundation, M2 Browser Core, M3 Download Engine (owner-tested)
- v0.3.x: Settings hub, video detection + quality sheet, HLS (multi-stream selector), notifications + live strip, bottom-up Tabs view, address bar suggestions, Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard + banner cleanup, Custom Media Player
- Finished and confirmed by owner: combined CI build + device tests, Settings "Toolbox", Retry / resumeData check (HLS rows), player extras (Now Playing, remembered position), cleaner start page + toggles, tab restore, M5 ad blocker (base), docs debt (PROJECT_NOTES)
- Note: those items were not re-read in code by this session; details are in CHANGELOG / PROJECT_NOTES.

## Done in code, NOT built / device-tested yet (owner runs ONE combined build next)
- Ad blocker v2 (d46beac): `Browser/AdFilterLists.swift` (parser + `AdFilterStore`), rewritten `Browser/AdBlocker.swift`, rewritten `Views/AdBlockSettingsPage.swift` (DNS note removed).
  - Lists downloaded at runtime: EasyList (on), OISD Small (on), EasyPrivacy (off), own https list URLs; weekly auto-update + "Update now"; per-list toggle with counts.
  - Parser keeps only `||domain^` (+ `$third-party`), hosts lines, plain / `*.domain` lines, simple `##.class` / `###id` hiding rules. List domains are blocked only for third-party requests; cap 90,000 domains + 3,000 selectors; "Hide ad slots on pages" switch; basic-list fallback if WebKit refuses the big list.
- Link long-press menu (fff0437): `Browser/LinkMenu.swift` (`LinkMenuHook` script + `BrowserTab` extension), one line in `BrowserTab.rebuildScripts`. Link: Open in New Tab, Download Link, Copy Link (+ system actions); image: Download Image (own download engine with the tab's referer / UA / cookies). Main frame only; no-extension image saved as .jpg; if the menu never appears the SDK's Swift name of `contextMenuConfigurationForElement` differs.
- Per-site settings (this commit): new `Browser/SiteSettings.swift` (`SiteSettings`, `SiteSettingsStore`, `BrowserTab` extension `applySiteSettings` / `applySitePageZoom`), new `Views/SiteSettingsSheet.swift`, menu tile "Site" in `BrowserMenuSheet`, `BrowserTab` edits (`siteOverridePopup`, `popupGuardWanted`, `refreshScriptsIfNeeded`, decidePolicyFor / didCommit / toggleDesktopMode hooks).
  - Per registrable domain (m. / www. share): Desktop site (Default / On / Off), Page zoom 50-300% (`WKWebView.pageZoom`, the whole page incl. text), JavaScript on / off (`allowsContentJavaScript`; userscripts still run), Pop-up guard (Default / On / Off), Ad blocking on / off (uses "Allowed sites" of Settings > Ad Blocking), Reset this site. The page reloads when the sheet closes if something needing a reload changed. Menu Desktop button keeps a site's own desktop setting in step.
  - No overview list of all customised sites yet (only per-site Reset).

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (owner order of work, ONE item per turn)
1. Page tools: save page as PDF (`createPDF`) / screenshot (`takeSnapshot`) into Downloads / Files.
2. Start page search suggestions (address bar already has them).
3. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename + auto-resume on network drop; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first).

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open (only known redirect networks, script-made clicks and invisible full-screen overlays are stopped); first compile of a big list can take a minute (cached afterwards).

## Exact next step
Owner: run ONE combined build (Actions > Build Unsigned IPA > Run workflow). If it fails, send the first error lines. Test list: Settings > Ad Blocking (lists download, counts show, a news site shows fewer ads, a broken site works after adding it to Allowed sites); long-press a link (4 actions + system ones) and an image (Download Image appears in Downloads); menu > Site on a page (desktop / zoom / JavaScript off / pop-up guard / ad blocking, then close the sheet = page reloads).
After the build is green: backlog item 1 (Page tools).
