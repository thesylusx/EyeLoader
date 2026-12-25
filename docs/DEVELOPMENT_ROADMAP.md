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
2. URLSession reliability source batch: Pause suspends existing background tasks instead of cancelling them for resume data; Resume reattaches to suspended tasks and safely recreates missing unfinished parts. Strong ETag / Last-Modified validators with If-Range, exact Content-Range checks, part-size validation, unique task identities and orphan artifact cleanup are now in source. Build/device verification pending.
3. Device matrix: large page download + Airplane Mode; Wi-Fi/cellular transition; Pause/Resume; repeated interruptions; Remove; background; terminate/relaunch; nil/invalid resume data; one-time/cookie/POST cases; final size/openability; no duplicate rows or temp leaks.
4. Normal URLSession audit: verify Accept-Ranges, Content-Range, HTTP 206, actual 2–4 part count, merge integrity, server ignores Range, expired links, 401/403/404/410, background relaunch recovery.
5. Download UX: search/filter/rename only after file identity/state rules are stable; verify queue, speed/ETA, notifications, storage cleanup.
6. HLS: feasibility audit first for muxing, codecs/containers, device memory, storage, and unsigned build impact. No implementation before that audit.
Exit gate: Xcode build passes and owner confirms the interruption/regression matrix on iPhone.
Boundary: WebKit resume is same-process only in this design. If no resume data is returned, URLSession fallback may fail for one-time or POST-only links.

## Phase 2 — Media player and fullscreen
Source implementation is now present on `feat/ui-ux-premium`; the latest Player orientation/dismissal commit is `bc0fb0f076daeedd97db01edf7e70a5b3977bcd2`. This is not yet Xcode-build-verified or device-tested.
- [x] Custom player, background audio, Now Playing, remembered position, fullscreen, transport controls and playback speed (baseline implementation; latest UI batch still needs regression testing).
- [x] Seek bar/drag-to-seek, ±10 s controls, left/right double-tap seeking, external SRT/WebVTT import/display and subtitle delay controls are present in source.
- [x] Portrait-first player entry, in-player Portrait/Landscape toggle, restore the orientation shape present on entry, center-zone downward swipe-to-dismiss, and side-zone brightness/volume gestures are present in source.
- [ ] Build the branch with the manual unsigned IPA workflow (owner-triggered only) and run the full Player regression on iPhone.
- [ ] Specifically test orientation changes in both directions without playback reset; restore orientation on exit; center/side swipe boundaries; gesture cancellation; controls/scrubber hit testing; seek/double-tap; subtitles/delay; playback speed; background audio and Now Playing.
- [ ] Evaluate long-press 2x and PiP independently. MKV/WebM remains a separate last-priority build-risk investigation.

## Phase 3 — Browser UI/UX and settings
- [IN CODE / BUILD PENDING] Library consistency: search-field and bookmark/history row spacing now use shared Theme tokens; search, deletion and context-menu behavior unchanged.
- [IN CODE / BUILD PENDING] Start Page consistency: section spacing and search/shortcut typography now use shared Theme tokens; search suggestions, navigation, shortcut actions and fixed icon/touch geometry preserved.
- [IN CODE / BUILD PENDING] Bottom Bar consistency: tab-count typography and pill inset now use shared Theme tokens; button glyphs, 50 pt controls, download strip and actions preserved.
- [IN CODE / BUILD PENDING] Settings Hub spacing: brand card and navigation rows now use shared Theme spacing tokens; navigation order and destinations unchanged.
- [IN CODE / BUILD PENDING] Address Bar consistency: field/Cancel/badge typography and common insets now use shared Theme tokens; fixed lock/reload/media glyph sizes and behavior remain unchanged.
- [IN CODE / BUILD PENDING] Browser Menu theme consistency: tile labels, badges, grid/sheet spacing and script-command rows now use shared Theme tokens; fixed icon sizes and touch areas are retained.
- [IN CODE / BUILD PENDING] Customised Sites overview: lists saved display/protection overrides and ad-block exemptions together; per-site reset clears both stores. Editing individual values remains in Menu > Site.
- [IN CODE / BUILD PENDING] Downloads presentation consistency batch 2: common typography, spacing and surface radii now use shared Theme tokens; SF Symbol sizes and download behavior remain unchanged.
- [IN CODE / BUILD PENDING] Theme consistency batch 1: Theme picker/quick sheet and Userscripts list/editor now use shared NovaSurf typography, spacing, radius and surface tokens. Verify Light/Dark and Dynamic Type in the next combined build.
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

## Current active batches
- Current owner sequencing: nine UI/Settings source batches plus the Tab Switcher fix and download reliability source port are accumulated on `fix/tab-switcher-stable-layout`; do not trigger the manual workflow or begin device testing until the owner gives the next command.
- `feat/ui-ux-premium` — Player/UI source through `bc0fb0f076daeedd97db01edf7e70a5b3977bcd2`; orientation, swipe-to-dismiss, seeking, speed and external subtitle work recorded above. Xcode build and iPhone tests pending.
- `fix/webkit-download-resume` — source branch for the download-engine changes. Its three source files have been deliberately ported to `fix/tab-switcher-stable-layout`; no branch-wide merge was performed.
- `fix/tab-switcher-stable-layout` — Tab Switcher P0 source fix, Theme/Settings/Browser presentation batches (including Start Page and Bottom Bar), Customised Sites overview, and the three-file download reliability port. Source committed; Xcode build/device verification pending. It is based on `feat/ui-ux-premium`.
