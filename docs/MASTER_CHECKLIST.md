# EyeLoader - Master Feature Checklist

Updated: 2026-12-20. Tags: `[DONE]` / `[IN CODE - NOT BUILT]` / `[DEVICE TEST PENDING]` / `[PENDING]` / `[DROPPED]`. See `DEVELOPMENT_ROADMAP.md` and `WORK_LOG.md`. Preserve native SwiftUI + WKWebView and the manual unsigned IPA workflow.

## A. Settings
- [DONE] Settings hub (General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About), notifications toggle, Toolbox page
- [DONE] Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset
- [PENDING] Overview list of all customised sites in Settings

## B. Browser
- [DONE] WKWebView tabs, tab switcher (bottom-up), address bar + suggestions, history, bookmarks, desktop site, dark page, find on page
- [DONE] Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard, banner cleanup
- [DONE] Cleaner start page + toggles, tab restore
- [DONE] Link long-press menu: Open in New Tab, Download Link, Copy Link, Download Image
- [IN CODE - NOT BUILT] Tab gestures: address bar swipe (previous tab / new tab), long-press address = Copy Link / Share / Paste & Go; long-press tab count = new tab
- [IN CODE - NOT BUILT] Page tools: save as PDF / screenshot (visible viewport screenshot only; video/DRM regions may be black)
- [IN CODE - NOT BUILT] Start page search suggestions (local bookmarks/history data only)
- [PENDING] Backup / restore (JSON via Files)
- [DROPPED] Private tab, DNS section

## C. Video detection & HLS
- [DONE] In-page media detection, quality sheet, HLS parser + downloader, multi-stream selector
- [PENDING] HLS video + audio merge (feasibility check first)

## D. Notifications & live progress
- [DONE] Local notifications, live strip, bottom bar ring + badge
- [DROPPED] Live Activity / Dynamic Island

## E. Downloads
- [IN CODE - DEVICE TEST PENDING] Multi-part background URLSession engine, in-place task suspension for Pause / Resume, speed / ETA, page-click downloads, multi-select, notifications and live progress.
- [IN CODE - NOT BUILT] NetworkAutoResume for normal URLSession download rows (connectivity-only failures; max 5 attempts; WebKit/HLS excluded).
- [DEVICE PARTIAL] WebKit page-download resume-data handling on `fix/webkit-download-resume`; earlier Pause/Resume test passed, but TestFile.to returned no resume data on Pause; Airplane Mode recovery varies by site; same-process only, fallback may restart.
- [IN CODE - NOT BUILT] Normal URLSession multipart integrity hardening: exact Content-Range validation and If-Range using strong ETag / Last-Modified when available; suspicious range falls back to single stream.
- [IN CODE - NOT BUILT] Normal URLSession Pause now suspends existing background tasks rather than cancelling them for resumeData; direct-link device verification is pending.
- [IN CODE - NOT BUILT] Multipart validator echo is strict when a probe validator exists; HTTP 416 fresh-range responses fall back to a fresh single-stream request, and stale expected size is cleared when no trustworthy total is supplied.
- [IN CODE - NOT BUILT] Startup recovery verifies completed part files against recorded/expected sizes and cleans orphaned part folders, uncommitted URLSession temp files, interrupted merge temp files, and stale WebKit temp folders.\n- [IN CODE - NOT BUILT] Batch 007: Pause/Resume task snapshots recheck current row state before changing task state; cancellation captures exact live task identities so fallback/retry cannot cancel a replacement task.
- [PENDING] Search / filter / rename; device-verify actual multi-range behavior, final file openability, and background relaunch.
- [DONE] Owner confirms final downloaded file works correctly in practical use (functional integrity PASS; trusted checksum not compared).

## F. Player
- [DONE] Custom player, background audio, rotate / fullscreen, Now Playing controls, remembered position
- [PENDING] Swipe volume / brightness, long-press 2x, subtitles, Picture in Picture; mkv / webm via library (last, build-risk check)

## G. Ad blocker
- [DONE] M5 base blocker, Ad blocker v2 (downloadable lists, third-party-only rules, ad-slot hiding, fallback)
- [PENDING] Block taps on `target=_blank` links to unknown ad domains (needs a safe native check; only known redirect networks are stopped now)

## Work order
1. [SOURCE AUDIT COMPLETE] Download lifecycle review covers background/relaunch reconciliation, retry/fallback races (including late callbacks and replacement-task cancellation), temporary-file cleanup, and WebKit nil-resume behavior. Batch 007 race harness + changed-method syntax parse passed. Full-project parse, iOS build, and device verification remain pending until the owner approves the combined test gate.
2. At that gate, verify the download changes together with tab gestures, Page tools, start-page suggestions, and normal URLSession network auto-resume.
3. Only after the download reliability gate is clear, move to the next backlog feature.
4. Settings customised-sites overview; backup/restore; Downloads search/filter/rename.
5. Media player extras and HLS merge feasibility audit; codec-library work last.
6. Follow DEVELOPMENT_ROADMAP.md for security, UI, tabs, ad blocker, userscripts, tools, and final stability.
