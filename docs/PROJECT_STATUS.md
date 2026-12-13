# EyeLoader - Project Status

Updated: 2026-12-14. Base: `main`. Detailed history lives in `CHANGELOG.md`, file map in `PROJECT_MAP.md`.

## Done (owner-confirmed 2026-12-14)
- M1 Foundation, M2 Browser Core, M3 Download Engine (owner-tested)
- v0.3.x: Settings hub, video detection + quality sheet, HLS (multi-stream selector), notifications + live strip, bottom-up Tabs view, address bar suggestions, Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard + banner cleanup, Custom Media Player
- Items finished and confirmed by owner: combined CI build + device tests, Settings "Toolbox", Retry / resumeData check (HLS rows), player extras (Now Playing, remembered position), cleaner start page + toggles, tab restore, M5 ad blocker (base), docs debt (PROJECT_NOTES)
- Note: this session did not re-read the code for these items; details are in CHANGELOG / PROJECT_NOTES.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (all out of scope or risk the unsigned build).

## Backlog (owner order of work, ONE item per turn)
1. Ad blocker v2: plug in ready-made filter lists (EasyList / AdGuard / OISD-style) converted to `WKContentRuleList`, per-list toggles, list update, whitelist per site, also blocks `target=_blank` link pop-ups.
2. Link long-press menu: Open in new tab, Download link, Copy link, Save image.
3. Per-site settings: desktop mode, text zoom, JavaScript on/off, pop-up guard on/off (per host).
4. Page tools: save page as PDF (`createPDF`) / screenshot (`takeSnapshot`) into Downloads / Files.
5. Start page search suggestions (address bar already has them).
6. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename + auto-resume on network drop; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first).

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Pop-up guard is heuristic; tapped `target=_blank` links are only stopped once ad blocker v2 lands.

## Exact next step
Backlog item 1 (Ad blocker v2). Read only the ad-blocker files + `BrowserSettings.swift` / `SettingsPages.swift` sections it touches, then ONE build after items 1-2.
