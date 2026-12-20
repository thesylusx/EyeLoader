# NovaSurf — Master Development Roadmap

Updated: 2026-12-20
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
- Earlier owner test on NovaSurf 0.3.3 (36): page-triggered 900.36 MB .m4v from Bunkr failed to resume after Airplane Mode; Retry restarted from the beginning.
- Batch 001 fix was built and installed by the owner. Pause/Resume is confirmed working. Airplane Mode recovery is PARTIAL PASS: works on some sites, not others.
- Owner confirms the final downloaded file works in practical use (functional integrity PASS; no trusted SHA-256 comparison).
- Batch 002 adds multipart Content-Range validation and If-Range validators; it is pushed but not yet built or device-tested.
- Follow-up source audit now requires a captured ETag/Last-Modified to be echoed unchanged on 206 responses, handles HTTP 416 by abandoning a stale split range plan, and clears stale expected size when the fallback response cannot provide a trustworthy total. These changes are source-only and not yet built/device-tested.
- Startup recovery now verifies completed part files against persisted and expected sizes, removes uncommitted .dl and interrupted merged.tmp files, deletes orphaned part directories, and clears the dedicated WebKit temp root after process relaunch. Retryable part and resume files are preserved.
- Latest owner test: TestFile.to page-click download entered the list, but WebKit returned no resume data on Pause. Direct-link Pause showed “Paused • 12.3 MB” and “Restarts from the beginning” in the installed build.
- Source follow-up now suspends existing background URLSession tasks in place instead of cancelling them for manual resumeData; this code is not yet built or device-tested.

## Phase 0 — Baseline and project control
- [x] Confirm repository, bundle ID, deployment target, XcodeGen source, and manual unsigned IPA workflow.
- [x] Establish status, checklist, source map, roadmap, and work log.
- [ ] Run a fresh combined CI build from the intended commit; record tag, Actions run, artifact, and installed build.

## Phase 1 — Download engine reliability (highest priority)
Goal: predictable behavior through network changes, retries, and app lifecycle events.
1. WKDownload: preserve resumeData outside items.json; capture from cancel(completionHandler:) and didFailWithError; resume on the originating WKWebView; bound retained WebViews; clean state on removal/completion. Some servers may return no resume data; keep the fallback explicit and do not promise universal page-download resume.
2. Device matrix: large page download + Airplane Mode; Wi-Fi/cellular transition; Pause/Resume; repeated interruptions; Remove; background; terminate/relaunch; nil/invalid resume data; one-time/cookie/POST cases; final size/openability; no duplicate rows or temp leaks.
3. Normal URLSession audit: verify Accept-Ranges, HTTP 206, actual 2–4 part count, merge integrity, server ignores Range, expired links, 401/403/404/410, and background relaunch recovery. Verify in-place Pause/Resume on the 1 GB direct-link case, including task reconciliation after app relaunch.
   - [x] Source hardening: validate exact Content-Range start/end/total for each 206 part.
   - [x] Source hardening: capture strong ETag or Last-Modified and send If-Range when available.
   - [ ] Build and owner-device test the new multipart validation; source code alone is not a pass.
4. Download UX: search/filter/rename only after file identity/state rules are stable; verify queue, speed/ETA, notifications, storage cleanup.
5. HLS: feasibility audit first for muxing, codecs/containers, device memory, storage, and unsigned build impact. No implementation before that audit.
Exit gate: Xcode build passes and owner confirms the interruption/regression matrix on iPhone.
Boundary: WebKit resume is same-process only in this design. If no resume data is returned, URLSession fallback may fail for one-time or POST-only links.

## Phase 2 — Media player and fullscreen
- Audit WKWebView fullscreen callbacks and custom AVPlayer ownership before changes.
- Preserve playback session when entering/exiting fullscreen where possible; test multiple sites, orientation, background audio, Now Playing, interruptions, route changes, and return-to-page.
- Evaluate PiP, subtitles, swipe brightness/volume, and long-press 2x independently; do not promise DRM or unsupported codecs.

## Phase 3 — Browser UI/UX and settings
- Finish customised-sites overview in Settings.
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
fix/webkit-download-resume — Batch 001 WKDownload resume; Batch 002 multipart integrity hardening; follow-up in-place background URLSession task suspension for direct-link Pause/Resume. The latest source changes are pushed but not built or device-tested. Build only at a meaningful combined test gate with owner approval.
