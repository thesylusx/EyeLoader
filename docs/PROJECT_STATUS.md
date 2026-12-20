# EyeLoader - Project Status

Updated: 2026-12-20. App: NovaSurf. Baseline: `main` at `9d07e3a`. Master plan: `DEVELOPMENT_ROADMAP.md`; batch history: `WORK_LOG.md`; detailed history: `CHANGELOG.md`; file map: `PROJECT_MAP.md`.

## Done and owner-confirmed (combined build green, everything works, 2026-12-14/15)
- M1 Foundation, M2 Browser Core, M3 Download Engine
- v0.3.x: Settings hub + Toolbox, video detection + quality sheet, HLS (multi-stream), notifications + live strip, Tabs view, address bar suggestions, Userscripts engine v2, pop-up / ad-redirect guard + banner cleanup, Custom Media Player (Now Playing, remembered position), cleaner start page, tab restore, Retry / resumeData check
- Ad blocker v2: downloadable lists (EasyList, OISD Small, EasyPrivacy, own https URLs), third-party-only list rules, ad-slot hiding, weekly update, basic-list fallback (`AdFilterLists.swift`, `AdBlocker.swift`, `AdBlockSettingsPage.swift`)
- Link long-press menu: Open in New Tab, Download Link, Copy Link, Download Image (`LinkMenu.swift`)
- Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset (`SiteSettings.swift`, `SiteSettingsSheet.swift`)

## Built in the owner's installed IPA; individual device tests still pending
- Tab gestures: address bar (not typing) swipe right-to-left = previous tab, left-to-right = new tab; long-press on the address text = Copy Link / Share / Paste & Go; long-press on the tab-count button = new tab. Files: `Browser/TabGestures.swift`, `AddressBar.swift`, `BrowserBottomBar.swift`. Swipe needs > 60 pt, mostly horizontal; on the first tab right-to-left does nothing.
- Page tools (110dc14): menu tiles "PDF" (whole page, one continuous PDF page) and "Screenshot" (visible area, PNG). New `Browser/PageTools.swift`; tiles in `BrowserMenuSheet.swift`. Output goes through `DownloadManager.webBegin / webNamed / webFinished` (Downloads list + Files app), name = "<page title> yyyyMMdd-HHmmss.pdf|png". Limits: screenshot = visible part only; video / DRM areas can be black.
- Start page search suggestions (ea8a059): typing in the start page search bar lists matching bookmarks + history under it (same `AddressSuggestionEngine` as the address bar, up to 6; tap = open, arrow = copy into field). Only `Browser/StartPageView.swift` changed; local data only, no network.
- Download auto-resume on network drop (ea8a059): new `Downloads/NetworkAutoResume.swift` (NWPathMonitor, started in `EyeLoaderApp.swift`). When the connection returns, items that FAILED only for connectivity ("No internet connection." / "The connection timed out." / "The connection was lost." / "Could not reach the server.") are resumed via `DownloadManager.resume` (uses resume data), max 5 auto-resumes per item, toast "Network is back: resuming N downloads". Web (page-click) and HLS rows are skipped. Engine file itself unchanged.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (owner order; finish one complete task before starting the next)
1. ~~Page tools~~ (in code)
2. ~~Start page search suggestions~~ (in code)
3. Overview list of customised sites in Settings (per-site settings).
4. Own picks, in this order: backup / restore (bookmarks, history, userscripts, settings as JSON via Files); Downloads search / filter / rename; player swipe volume / brightness, long-press 2x, `.srt` / `.vtt` subtitles, Picture in Picture; HLS video + audio merge (feasibility check first); mkv / webm via a library (last, build-risk check first). (auto-resume on network drop: done in code)

## Known limits (short)
- Page-click downloads (WebKit) can pause only when WebKit returns resume data; TestFile.to returned none in the latest owner test. WebKit resume remains same-process only in this design.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open; first compile of a big list can take a minute (cached afterwards).
- Long-press image menu: main frame only; no-extension image saved as .jpg.
- Page tools rows are "web" rows: a failed/removed one cannot be retried from the list (just save again from the menu).
- Auto-resume works only while the app process is alive (foreground or short background time); the background URLSession itself keeps waiting for the network on its own.

## Current owner-confirmed device result
- Owner reports the feature-branch GitHub Actions IPA workflow completed successfully and the IPA was installed on the iPhone. Exact workflow run, IPA version, and build number were not supplied.
- PARTIAL: an earlier manual Pause → Resume test worked, but latest TestFile.to page-click download returned no WebKit resume data on Pause.
- FAIL (observed in installed build): direct-link Pause showed “Paused • 12.3 MB” and “Restarts from the beginning”. The exact installed build SHA and response validator headers were not recorded.
- PARTIAL PASS: Airplane Mode interruption recovery works on some sites, but not others. Treat as server/site-dependent, not a universal pass.
- PASS (owner-confirmed): final downloaded file works correctly in the owner's practical test. Formal trusted-checksum comparison was not performed; this is recorded as a functional integrity PASS, not cryptographic verification.
- Still not reported: repeated interruptions, Remove during pause/resume, background behavior, app termination/relaunch, and temporary-file cleanup. The new in-place task-suspension source change has not yet been built or tested.

## Current implementation batches
- Batch 001: WKDownload resume/pause integration. Owner confirms Pause/Resume works; Airplane Mode recovery is partial and varies by site. See `WORK_LOG.md`.
- Batch 002: normal URLSession multipart integrity hardening. Source now validates each 206 Content-Range against the requested part and uses a strong ETag or Last-Modified with If-Range when available. A suspicious range falls back to single-stream; when the response supplies a trustworthy identity-encoded size, the expected total is refreshed.
- Batch 002 and follow-up download hardening are pushed but NOT built or device-tested yet. Direct-link Pause suspends existing background URLSession tasks in place; Resume reactivates them through the normal scheduler. Unique per-task identifiers isolate retry/fallback callbacks. Missing tasks are recreated from their original part ranges. Multipart 206 responses require an unchanged echoed validator when one was captured; fresh HTTP 416 failures fall back to single-stream. Startup now validates persisted part sizes and cleans orphaned URLSession/WebKit temp artifacts while preserving retryable part and resume data. Each URLSession task now has a unique identity so late callbacks cannot clear a replacement task's state; progress is aggregated by part. A stale HTTP 206 from a replaced multipart task is rejected after fallback to a full-file request.

## Branch / PR state
- Feature branch `fix/webkit-download-resume` is synchronized with `main` (0 commits behind). Feature commits remain isolated on the PR branch; `main` was not modified. `main` was not changed.
- PR #2 remains Draft/open; GitHub currently reports `mergeable=true`. It is intentionally not merged or marked Ready while the combined build/device gate is pending.

## Exact next step
The targeted download lifecycle source audit is complete; no additional code change was justified in the final pass. Prepare the combined source verification and device-test gate: full-project Swift parse, XcodeGen / iOS Release build, then owner iPhone tests for direct-link Pause/Resume, WebKit nil-resume fallback, multipart integrity, network interruption, and background/relaunch behavior. Do not trigger GitHub Actions until the owner explicitly approves that meaningful combined test gate. Full plan: `DEVELOPMENT_ROADMAP.md` and `MASTER_FEATURE_LIST.md`.
