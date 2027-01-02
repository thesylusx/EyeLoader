# NovaSurf — Master Development Roadmap

Updated: 2026-12-25
Repository: thesylusx/EyeLoader · App: NovaSurf · Bundle ID: com.novasurf.app
Baseline: main at 8360e0d58a04ca6fa6c69af60f9711e96295a3ee · Minimum iOS: 16.0

## Product goal
Build a dependable, fast, privacy-conscious native iOS browser with a capable download manager and media experience. Keep the app native SwiftUI + WKWebView. Preserve the unsigned GitHub Actions IPA workflow; the owner signs and installs the IPA independently. Optimize for real iPhone use, not feature-count screenshots.

## Operating rules
1. Work in coherent batches on a feature branch; avoid tiny disconnected commits.
2. Keep main releasable. Never merge, release, or trigger the manual IPA workflow as a side effect of code editing.
3. Every batch updates this roadmap, PROJECT_STATUS.md, MASTER_CHECKLIST.md, WORK_LOG.md, PROJECT_MAP.md, and CHANGELOG.md where applicable.
4. Distinguish source-confirmed, CI-build-confirmed, and owner-device-tested. Swift parsing is not an Xcode build; a green build is not a device test.
5. Preserve iOS 16 compatibility, XcodeGen as the project source, no unjustified dependencies, no widget/extension targets, and no signing secrets in GitHub.
6. Keep WKDownload, normal URLSession/multipart, and HLS download paths distinct.

## Current baseline and failure
- Installed/tested app reported by owner: NovaSurf 0.3.3 (36).
- Owner's real-device test: page-triggered 900.36 MB .m4v from Bunkr was interrupted by Airplane Mode. WebKit showed 'The network connection was lost'; Retry restarted from the beginning. FAIL.
- Source cause: WebDownloadHandler previously discarded optional WKDownload resume data; DownloadManager converted the WebKit row to normal URLSession, potentially losing cookies, referer, POST body, and one-time URL context.
- The source fix is pushed to fix/webkit-download-resume. Xcode build and device verification are still pending.

## Phase 0 — Baseline and project control
- [x] Confirm repository, bundle ID, deployment target, XcodeGen source, and manual unsigned IPA workflow.
- [x] Establish status, checklist, source map, roadmap, and work log.
- [ ] Run a fresh combined CI build from the intended commit; record tag, Actions run, artifact, and installed build.

## Phase 1 — Download engine reliability (highest priority)
Goal: predictable behavior through network changes, retries, and app lifecycle events.
1. WKDownload: preserve resumeData outside items.json; capture from cancel(completionHandler:) and didFailWithError; resume on the originating WKWebView; bound retained WebViews; clean state on removal/completion.
2. Device matrix: large page download + Airplane Mode; Wi-Fi/cellular transition; Pause/Resume; repeated interruptions; Remove; background; terminate/relaunch; nil/invalid resume data; one-time/cookie/POST cases; final size/openability; no duplicate rows or temp leaks.
3. Normal URLSession audit: verify Accept-Ranges, Content-Range, HTTP 206, actual 2–4 part count, merge integrity, server ignores Range, expired links, 401/403/404/410, background relaunch recovery.
4. Download UX: search/filter/rename only after file identity/state rules are stable; verify queue, speed/ETA, notifications, storage cleanup.
5. HLS: feasibility audit first for muxing, codecs/containers, device memory, storage, and unsigned build impact. No implementation before that audit.
Exit gate: Xcode build passes and owner confirms the interruption/regression matrix on iPhone.
Boundary: WebKit resume is same-process only in this design. If no resume data is returned, URLSession fallback may fail for one-time or POST-only links.

## Phase 2 — Media player and fullscreen
- Audit WKWebView fullscreen callbacks and custom AVPlayer ownership before changes.
- Preserve playback session when entering/exiting fullscreen where possible; test multiple sites, orientation, background audio, Now Playing, interruptions, route changes, and return-to-page.
- Evaluate PiP, subtitles, swipe brightness/volume, and long-press 2x independently; do not promise DRM or unsupported codecs.

## Phase 3 — Browser UI/UX and settings
- [IN CODE - NOT BUILT] Customised-sites overview in Settings is implemented on `feat/custom-site-settings-overview`; build and device verification remain pending.
- Refine address bar, bottom bar, tab switcher, menu, downloads list, and start page against existing purple native design references.
- Improve Dynamic Type, VoiceOver, contrast, 44 pt controls, and keyboard behavior.
- No wholesale redesign without screen-by-screen specification and owner screenshots.

## Phase 4 — Tab management
- Verify restore, popup parent-child navigation, close-all, background loading, and tab gestures.
- Consider grouping only after memory/performance measurements; define background WebView eviction while keeping active downloads alive.

## Phase 5 — Privacy and security
- Prioritize D1 userscript bridge security: source notes indicate scripts currently run in page world and a hostile page may tamper with built-ins early.
- Evaluate per-userscript named WKContentWorld isolation and dedicated native handlers; validate message.world, webView, script identity, enabled state, and trusted native navigation state.
- Preserve GM API compatibility; do not fake synchronous unsafeWindow or silently change @connect policy.
- Audit cookie/site-data clearing, per-site permissions, popup/redirect guard, and any future private mode. Device-test frames, redirects, SPA navigation, and compatibility.

## Phase 6 — Ad blocker
- Maintain list update/fallback and per-site allowlist.
- Consider blocked-request stats/custom rules only if maintainable.
- Improve unknown target=_blank ad-link handling with native URL checks; protect sign-in, payment, download, and user-initiated navigation.
- Measure breakage and filter-list compile time.

## Phase 7 — Userscripts and website controls
- Complete D1 security boundary before expanding privileged GM APIs.
- Improve install/update/disable/delete, @require readiness, @resource, missing GM APIs, and per-site script controls with compatibility tests.

## Phase 8 — Browser tools and backup/restore
- Verify existing PDF/screenshot tools and start-page search suggestions in one combined build.
- Add versioned JSON export/import for bookmarks, history, userscripts, and settings with validation, preview, and rollback.
- Keep downloaded media out of settings backup unless requested; assess translation privacy/cost before selecting an implementation.

## Phase 9 — Stability and release readiness
- Regression: startup/restore, tabs, navigation, all download paths, HLS, player, userscripts, ad blocker, settings, storage, notifications.
- Profile memory, battery, thermal behavior, startup, and large-file handling on the target iPhone.
- Check accessibility, localization, migration, crash recovery, cleanup; release only after gates pass.

## Deferred unless scope changes
- App Store distribution/signing secrets; widget or Live Activity extensions; custom system-wide DNS; DRM bypass; universal stream capture; guaranteed background work after force-quit; unsupported codecs.

## Current batch
fix/webkit-download-resume — WKDownload resume data, bounded originating-WebView retention, Pause/Retry integration, and synchronized project records. Swift syntax parsing passed; Xcode build and iPhone test remain pending.


## Current integration snapshot — 2026-12-25

- Canonical main at audit: `3c6a01dd4bf1a116ce44346f368ca51e26aa8150`.
- Source implementation is spread across feature branches; see `BRANCH_INTEGRATION_TRACKER.md`. Several branches are 9 commits behind current main and must be reconciled before merge.
- `feat/browser-gestures` contains tracking cleanup, site permissions, HTTPS preference, pinned/recently-closed tabs, pull-to-refresh, Reader Mode, User-Agent and player-speed changes. Source committed; no Xcode build or device verification.
- `fix/webkit-download-resume` remains Draft PR #2; exact latest full build and owner device test remain pending.
- `feat/advanced-tab-management` remains Draft PR #3; Actions run #41 passed and owner installed the IPA, but grouped-tab device regression remains pending.
- Canonical feature inventory and remaining-work list are on main in `NovaSurf_FEATURE_IMPLEMENTATION_STATUS.md` and `NovaSurf_REMAINING_WORK.md`.
- HLS muxing is not the next implementation task. Download reliability and tab-management regression have higher priority.

## Current batch

Documentation consolidation on main is complete. The critical download-resume source has now been ported into `integration/download-stability`, created from current main. Next: finish source-level review of the download lifecycle, then prepare one combined XcodeGen/iOS Release build and owner device test gate. Do not trigger Actions until the owner authorizes the build.


## 2026-12-25 security audit checkpoint

A source-level userscript bridge audit is recorded in `USERSCRIPT_BRIDGE_SECURITY_AUDIT.md`. The current implementation registers `eyeloaderGM` in the page world and runs userscripts in that same world; the per-launch token is not a strong origin/authentication boundary. Native live-WebView, frame, `@match`/`@exclude`, `@noframes`, and content-world validation should be added, followed by a dedicated named `WKContentWorld` migration with an explicit `unsafeWindow` compatibility plan. No security code change was made in this audit. This is the next security batch after download and tab-management verification.


## Live repository checkpoint — 2026-12-26

- Current `main`: latest documentation commits follow baseline `534f452534003d11dd4bbe8585aca4140557e0e8`.
- Draft PR #6 / `integration/download-stability`: 3 commits ahead / 0 behind (diverged after main-only documentation updates) main; exactly three download source files differ from main. Source review underway; build and iPhone matrix pending.
- Draft PR #3 / `feat/advanced-tab-management`: prior Actions run #41 passed and owner installed the IPA; grouped-tab regression pending.
- `feat/browser-gestures`: 164 ahead / 33 behind main; source-only cumulative browser batch, not safe for direct merge.
- Next: finish PR #6 source review, obtain owner authorization for build/device tests, then Tab Groups regression and consolidated browser regression. Keep HLS muxing deferred.


## Download integration correction — 2026-12-26

The active download candidate is Draft PR #6 on `integration/download-stability`: 3 commits ahead / 0 behind main, exactly three source files, mergeable=true. PR #4 was closed without merging because its documentation snapshot diverged from updated main; PR #2 remains superseded. No build or device test has run.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

### 2026-12-26 Settings progress
The customised-sites overview is source-implemented on `feat/custom-site-settings-overview`. It reuses the existing per-site settings store and does not change stored data formats. Build and device checks remain outstanding.


## 2026-12-26 — JSON Backup & Restore implementation candidate

- Added `Settings > Backup & Restore` using iOS Files JSON import/export.
- Format is versioned (`com.novasurf.browser-backup`, schema version 1) and limited to 25 MB.
- Includes bookmarks, history, start-page shortcuts, userscripts, GM value storage, customised-site overrides, and supported browser preference keys.
- Import validates the format/version, known keys, decodable stores, URL schemes and item limits before showing a count preview. Userscripts are called out as executable code. Restore verifies read-back and restores the pre-import snapshot if verification fails.
- Restore uses the app's existing UserDefaults persistence keys. The user must close and reopen NovaSurf for in-memory stores and browser configuration to reload.
- Excludes cookies/login sessions, web cache, downloads/active tasks and custom wallpaper image bytes.
- Source implementation only. No Swift syntax check, XcodeGen/iOS Release build, Actions run or iPhone test has been performed.
