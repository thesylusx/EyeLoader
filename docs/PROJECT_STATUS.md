# EyeLoader - Project Status

Updated: 2026-12-26. App: NovaSurf. Baseline: `main` at `534f452534003d11dd4bbe8585aca4140557e0e8`. Master plan: `DEVELOPMENT_ROADMAP.md`; batch history: `WORK_LOG.md`; detailed history: `CHANGELOG.md`; file map: `PROJECT_MAP.md`.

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

## Current owner-confirmed device result
- Installed build: NovaSurf `0.3.3 (36)`.
- FAIL: page-triggered 900.36 MB `.m4v` from Bunkr interrupted by Airplane Mode. WebKit reported `The network connection was lost`; Retry restarted from the beginning.
- This is the critical Phase 1 defect. The source fix is pushed to `fix/webkit-download-resume`; CI build and device verification are pending.

## Current implementation batch
- WKDownload resume/pause integration: capture WebKit resume data, resume on the originating WKWebView, bounded retained WebViews, cleanup, and explicit fallback. See `WORK_LOG.md`.
- Swift frontend syntax parsing passed for all Swift source files. This does not replace Xcode build or iPhone tests.

## Exact next step
Run the manual unsigned IPA workflow for the feature-branch commit, then test: (1) large page download + Airplane Mode interruption + Retry, (2) Pause/Resume, (3) repeated interruption, (4) Remove during pause/resume, (5) app background, (6) app termination/relaunch, (7) final file size/openability and duplicate/temp-file cleanup. Only after Phase 1 device tests pass should the next download-engine audit begin. Full plan: `DEVELOPMENT_ROADMAP.md`.

## Current integration status — 2026-12-25

The earlier sections describe the 2026-12-20 baseline. The authoritative current feature-by-feature status is `NovaSurf_FEATURE_IMPLEMENTATION_STATUS.md`; branch and merge decisions are in `BRANCH_INTEGRATION_TRACKER.md`.

### Source work since the 2026-12-20 baseline
- Cumulative branch `feat/browser-gestures`: tracking cleanup, per-site media permissions, Prefer HTTPS, pinned tabs, Recently Closed, pull-to-refresh, Reader Mode with text-size/appearance controls, User-Agent presets plus per-site custom value, and playback speed choices through 4x.
- This cumulative branch has no Xcode/iOS build or iPhone device verification. It diverges from main and is historical; do not merge it directly.
- PR #2 (`fix/webkit-download-resume`) was closed as superseded, not merged. Its three download source files are now on `integration/download-stability`; active review is Draft PR #6.
- Draft PR #3 (`feat/advanced-tab-management`): Tab Groups/reordering/session persistence. Actions run #41 passed and owner installed the IPA; grouped-tab device regression remains pending.

### Release discipline
- Main is the canonical documentation baseline. All roadmap, status, checklist, work log, changelog, feature inventory, remaining-work and branch-tracker documents must be present and updated on main.
- Source branches are not automatically production-ready. Do not merge a Draft PR or claim a feature complete before its build and required device checks.
- No GitHub Actions run was triggered during this documentation update.

### Immediate priority
1. Download reliability and its critical Airplane Mode regression.
2. Tab Groups / tab-management device regression.
3. One consolidated build and browser-feature regression.
4. Userscript bridge security audit.
5. Customised-sites overview and backup/restore.
6. HLS feasibility/implementation after the above gates.

## 2026-12-25 — Active integration branch update

Created `integration/download-stability` from current main and ported the download reliability implementation from the older Draft PR #2 branch into its three affected source files. This avoids integrating from a branch that is behind main. The implementation remains source-only; no Xcode build or iPhone test was run. Download reliability is still the first verification priority.


## 2026-12-25 — Active download integration PR

Draft PR #6 (`integration/download-stability` → `main`) is the active download reliability review target. Live GitHub comparison on 2026-12-26 reports 3 commits ahead / 0 behind (diverged after main-only documentation updates); only `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift` differ from main. PR #2 and PR #4 were closed as superseded without merging. No Xcode build or owner iPhone test has been run.


## 2026-12-26 — Current continuation checkpoint

- Current main head: `534f452534003d11dd4bbe8585aca4140557e0e8`.
- Active code candidate: Draft PR #6 / `integration/download-stability`, 3 ahead / 0 behind main, three download source files only.
- Source-level review is in progress. It does not count as compilation, Xcode build, CI, or device verification.
- Player-only implementation is paused. HLS audio/video muxing is deferred until download reliability and tab-management gates are cleared.
- Next owner action, when ready: explicitly authorize the manual unsigned IPA workflow for PR #6 and run the documented download regression matrix on the iPhone.


## 2026-12-26 — PR #6 branch divergence correction

After the main-only documentation updates, live compare now reports `integration/download-stability` 3 commits ahead / 0 behind main and eight files changed from the merge base: the three intended download source files plus five documentation files. GitHub reports the PR is mergeable. Do not merge the stale documentation snapshots from the PR branch over canonical main docs. Reconcile the branch or recreate a current-main source-only candidate before any build/merge decision. The three download source files remain the intended code scope; no build/device test has run.


## 2026-12-26 — Clean download candidate

- Created `integration/download-stability` from the latest main and ported only `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift` from the reviewed source candidate.
- Opened Draft PR #6. Live compare: 3 commits ahead / 0 behind; exactly three source files changed; GitHub reports mergeable=true.
- Closed PR #4 without merging because its branch diverged after main-only documentation commits and carried stale documentation snapshots. PR #2 remains closed as superseded.
- No Xcode build, Actions run, or owner iPhone test has been performed. Do not merge until the exact PR #6 head passes the build and download regression matrix.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

## 2026-12-26 — Customised website settings overview
- [IN CODE - NOT BUILT] Settings now has a Website settings overview under General. It lists saved per-site desktop/mobile, zoom, JavaScript and pop-up guard overrides, with an individual Reset action.
- Uses the existing SiteSettingsStore and persistence key; no migration or duplicate settings store.
- Xcode build and iPhone verification are pending. No Actions workflow was triggered.


## 2026-12-26 — JSON Backup & Restore
- [IN CODE - NOT BUILT] Added `EyeLoader/Views/BackupRestoreSettingsPage.swift` and a Settings hub entry.
- Export produces a versioned JSON file through the iOS Files picker. Import checks the schema, allowed persistence keys, store decoding, HTTP(S) URLs, item limits and a 25 MB file cap before showing a preview.
- Restore replaces the selected backup domains in existing UserDefaults keys, verifies the read-back and rolls back to a validated pre-import snapshot if verification fails. Restart NovaSurf after restore to reload the in-memory stores.
- Included: bookmarks, history, shortcuts, userscripts, GM values, per-site settings and supported preferences. Excluded: cookies/login sessions, cache, downloads/active tasks and custom wallpaper image bytes.
- Build and device verification remain pending. No Actions workflow was triggered.
