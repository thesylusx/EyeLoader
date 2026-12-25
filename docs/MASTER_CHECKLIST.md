# EyeLoader - Master Feature Checklist

Updated: 2026-12-25. See `BRANCH_INTEGRATION_TRACKER.md` and `NovaSurf_FEATURE_IMPLEMENTATION_STATUS.md` for the canonical 24-feature inventory. Tags: `[DONE]` / `[IN CODE - NOT BUILT]` / `[DEVICE TEST PENDING]` / `[PENDING]` / `[DROPPED]`. See `DEVELOPMENT_ROADMAP.md` and `WORK_LOG.md`. Preserve native SwiftUI + WKWebView and the manual unsigned IPA workflow.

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
- [DONE] Multi-part background URLSession engine, pause / resume, speed / ETA, page-click downloads, multi-select, notifications and live progress.
- [IN CODE - NOT BUILT] NetworkAutoResume for normal URLSession download rows (connectivity-only failures; max 5 attempts; WebKit/HLS excluded).
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] WebKit page-download resume-data handling on `fix/webkit-download-resume`; same-process only, fallback may restart.
- [PENDING] Search / filter / rename; verify actual multi-range behavior and background relaunch on device.

## F. Native Player
- [DONE IN SOURCE] Native AVPlayer screen, audio-only stream presentation, Now Playing / remote commands, playback position, seek/scrubber, 0.5x–4x speed, double-tap ±10 s, horizontal swipe-to-seek, brightness/volume gestures, orientation, portrait-first entry and swipe-down dismissal.
- [IN CODE — NOT BUILT] Per-tab AVPlayer ownership/reuse, conditional prewarm, safe page/native handoff, background lifecycle, native PiP, SRT/WebVTT import/overlay/delay, press-and-hold 2x, visible Native Player setting, conservative supported-format handling.
- [DEVICE TEST PENDING] MP4 + HLS, first fullscreen/first frame, close/reopen, seek race, double audio, PiP enter/exit, background/foreground, interruptions, orientation restore, subtitle sync/delay, 0.5x–4x sync, long-press release, tab switch and page navigation.
- [DEFERRED — SEPARATE TASK] HLS download audio rendition/muxing and codec-library support for unsupported containers; neither is a Native Player UI dependency.

## G. Ad blocker
- [DONE] M5 base blocker, Ad blocker v2 (downloadable lists, third-party-only rules, ad-slot hiding, fallback)
- [PENDING] Block taps on `target=_blank` links to unknown ad domains (needs a safe native check; only known redirect networks are stopped now)

## Work order
1. Build + test WKDownload resume on iPhone (critical owner-reported failure).
2. Verify tab gestures, Page tools, start-page suggestions, and normal URLSession network auto-resume in one combined regression run.
3. Audit actual multipart Range/206 behavior and background recovery.
4. Settings customised-sites overview; backup/restore; Downloads search/filter/rename.
5. Exact-build and owner iPhone verification for Native Player completion; HLS download merge feasibility remains a separate task.
6. Follow DEVELOPMENT_ROADMAP.md for security, UI, tabs, ad blocker, userscripts, tools, and final stability.

## 2026-12-25 integration update

- [IN CODE - NOT BUILT] Tracking cleanup, per-site camera/microphone permissions, Prefer HTTPS, pinned tabs, Recently Closed, pull-to-refresh, Reader Mode, User-Agent presets/custom per-site User-Agent, and player speed through 4x are recorded in `NovaSurf_FEATURE_IMPLEMENTATION_STATUS.md`.
- [DEVICE TEST PENDING] Tab Groups: successful Actions run #41 and owner-installed IPA are recorded in Draft PR #3; grouped-tab regression still needs confirmation.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Download reliability is on Draft PR #6 (`integration/download-stability`); PR #2 is closed as superseded, not merged. Do not label the critical download interruption issue fixed until the combined iPhone matrix passes.
- [PENDING] Customised-sites overview, JSON backup/restore, Wi-Fi-only/speed limit, native CSS manager, DevTools, full-page screenshot, translation and remaining roadmap items.
- [DEFERRED] HLS audio/video muxing until download reliability, branch integration and build/device regression gates are cleared.

All project documentation is canonical on `main`; implementation may remain on feature branches until reviewed and tested. See `BRANCH_INTEGRATION_TRACKER.md`.

- [IN CODE - NOT BUILT] Download reliability source is now integrated on `integration/download-stability` from current main: task suspension/resume, unique task identity, range validators, 206/416 handling and part validation. Still requires Xcode build and owner iPhone regression.


## 2026-12-26 continuation update

- [IN CODE - NOT BUILT] PR #6 download reliability candidate is 3 commits ahead / 0 behind (diverged after main-only documentation updates) main and changes exactly three download source files. Build and owner iPhone matrix are still pending.
- [DEVICE TEST PENDING] PR #3 Tab Groups has a successful prior Actions run #41 and owner-installed IPA; actual group/session regression still needs confirmation.
- [IN CODE - NOT BUILT] Cumulative browser batch remains on `feat/browser-gestures` (164 ahead / 33 behind main); do not merge directly.
- [IN CODE — NOT BUILT] Native Player completion candidate is on feat/native-player-completion; no build/Actions/merge/device test has been performed.
- [DEFERRED] HLS download audio/video muxing and codec-library support remain separate from Native Player completion.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.