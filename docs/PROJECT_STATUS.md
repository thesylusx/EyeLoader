# EyeLoader - Project Status

Updated: 2026-12-14. Base: `main`. Detailed history lives in `CHANGELOG.md`, file map in `PROJECT_MAP.md`.

## Done (owner-confirmed 2026-12-14)
- M1 Foundation, M2 Browser Core, M3 Download Engine (owner-tested)
- v0.3.x: Settings hub, video detection + quality sheet, HLS (multi-stream selector), notifications + live strip, bottom-up Tabs view, address bar suggestions, Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard + banner cleanup, Custom Media Player
- Finished and confirmed by owner: combined CI build + device tests, Settings "Toolbox", Retry / resumeData check (HLS rows), player extras (Now Playing, remembered position), cleaner start page + toggles, tab restore, M5 ad blocker (base), docs debt (PROJECT_NOTES)
- Note: those items were not re-read in code by this session; details are in CHANGELOG / PROJECT_NOTES.

## Done in code, NOT built / device-tested yet
- Ad blocker v2 (commit d46beac): new `Browser/AdFilterLists.swift` (parser + `AdFilterStore`), rewritten `Browser/AdBlocker.swift`, rewritten `Views/AdBlockSettingsPage.swift` (DNS note removed).
  - Ready-made lists downloaded at runtime: EasyList (on), OISD Small (on), EasyPrivacy (off), plus own https list URLs; weekly auto-update + "Update now"; per-list toggle with domain / page-rule counts.
  - Parser keeps only `||domain^` (+ `$third-party`), hosts lines, plain / `*.domain` lines and simple `##.class` / `###id` hiding rules; path, per-site, regex and exception rules are skipped.
  - List domains are blocked only for third-party requests (a site's own files keep loading); parent domains cover subdomains; cap 90,000 domains + 3,000 hiding selectors; "Hide ad slots on pages" switch.
  - Rules are built off the main thread; if WebKit refuses the big list the basic (built-in) list is used; per-site "Allowed sites" still switch everything off.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (owner order of work, ONE item per turn)
1. Link long-press menu: Open in new tab, Download link, Copy link, Save image.
2. Per-site settings: desktop mode, text zoom, JavaScript on/off, pop-up guard on/off (per host).
3. Page tools: save page as PDF (`createPDF`) / screenshot (`takeSnapshot`) into Downloads / Files.
4. Start page search suggestions (address bar already has them).
5. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename + auto-resume on network drop; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first).

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open (only the known redirect networks, script-made clicks and invisible full-screen overlays are stopped); first compile of a big list can take a minute (cached afterwards); not compiled yet, if CI fails send the first error lines.

## Exact next step
Backlog item 1 (Link long-press menu). After items 1-2 run ONE combined build and test ad blocker v2 (Settings > Ad Blocking: lists download, counts show, a news site shows fewer ads, a site that breaks works after adding it to Allowed sites).
