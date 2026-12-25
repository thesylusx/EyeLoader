# NovaSurf — Master Feature & Goal Checklist

Updated: 2026-12-20
Repository: `thesylusx/EyeLoader` · App: NovaSurf · Bundle ID: `com.novasurf.app`
Purpose: one readable inventory of the product goal, implemented features, remaining work, test gates, and intentionally excluded scope.

Status meanings:
- [DONE] Source exists and owner has confirmed it working on a device.
- [DEVICE PARTIAL] Owner tested it; results vary by site or scenario.
- [IN CODE] Implemented in source, but not yet confirmed in an installed device build.
- [AUDIT] Existing implementation needs source review or compatibility testing.
- [PENDING] Not implemented.
- [DEFERRED] Intentionally out of scope unless the product direction changes.

## Product goal
A polished, dependable, fast, privacy-conscious **native iOS browser** with a strong integrated download manager and media experience. Native SwiftUI UI + WKWebView browser core. Personal distribution through unsigned GitHub Actions IPA; owner signs and installs independently. Prioritize reliability, not a feature-count contest.

## 0. Project foundation and delivery
- [DONE] SwiftUI app shell and native design system.
- [DONE] Per-tab WKWebView architecture and BrowserManager.
- [DONE] XcodeGen `project.yml` is the project configuration source.
- [DONE] Minimum deployment target iOS 16.
- [DONE] Manual GitHub Actions unsigned IPA workflow.
- [DONE] App identity: NovaSurf, bundle ID `com.novasurf.app`.
- [DONE] Keep signing certificates/secrets outside GitHub.
- [AUDIT] Keep build reproducible and verify every feature branch with a fresh IPA.
- [DEFERRED] App Store distribution and automatic signing.

## 1. Advanced Download Engine — highest priority
### 1A. Page-triggered WebKit downloads
- [DONE] Preserve the original webpage request through WKDownload so cookies, referer, POST context, and one-time links are not needlessly recreated.
- [DONE] Save completed page downloads in the app Downloads folder and show them in the download list.
- [IN CODE - DEVICE PARTIAL] Capture WebKit resume data on Pause and recoverable failures; resume through the originating WKWebView while that process/session remains alive. Some downloads return no resume data.
- [DEVICE PARTIAL] Pause → Resume worked in an earlier owner-installed test; current TestFile.to page-click test returned no WebKit resume data and Retry starts a new request.
- [DEVICE PARTIAL] Airplane Mode interruption recovery works on some sites but not others; server/site dependent.
- [DEVICE OBSERVATION] TestFile.to page-click download enters the list, but Pause reports “WebKit could not create resume data”; no continuation token was returned for this test.
- [AUDIT] Repeated interruptions, nil resume data, temporary-file cleanup, duplicate rows, and multiple simultaneous WebKit downloads.
- [PENDING] Improve fallback messaging/diagnostics for non-resumable or expired one-time links.
- [DEFERRED] Guaranteeing WebKit page-download resume after force-quit or app relaunch; current design cannot restore the original WKWebView.

### 1B. Direct URLSession / multi-connection downloads
- [DONE] Background URLSession architecture for ordinary direct-link downloads.
- [DONE] Probe with a byte-range request and choose 2–4 parallel parts when server range support is detected.
- [DONE] Fall back to a single stream when the server ignores Range.
- [IN CODE - DEVICE TEST PENDING] Pause now suspends existing background URLSession part tasks in place; Resume reactivates them. Missing tasks are recreated from their original ranges. Connectivity-failure resumeData handling remains.
- [IN CODE - DEVICE TEST PENDING] Multipart 206 responses now require the probed ETag/Last-Modified validator to be echoed unchanged when one was captured; HTTP 416 on a fresh range request abandons the split plan and retries as a fresh single stream. Unknown fallback size is cleared rather than trusting stale metadata.
- [IN CODE - DEVICE TEST PENDING] Startup recovery validates each completed part against its recorded and expected byte count; stale URLSession .dl / merge temp files, orphaned part directories, and abandoned WebKit temp downloads are cleaned without deleting retryable part/resume data.
- [DEVICE OBSERVATION] Owner's direct-link 1 GB test showed “Paused • 12.3 MB” and “Restarts from the beginning” in the installed build; exact build SHA and server validator headers were not captured.
- [DONE] Queue with a maximum of three active download items.
- [DONE] Progress, speed, ETA, pause, resume, retry, and download notifications.
- [IN CODE] Automatic network recovery for connectivity-only failures, limited to five attempts per item; WebKit and HLS rows are excluded.
- [IN CODE] Exact Content-Range validation for each HTTP 206 part; build/device verification pending.
- [IN CODE] Strong ETag or Last-Modified captured from the probe and sent with If-Range when available; suspicious responses fall back to single-stream; build/device verification pending.
- [AUDIT] Test 200/206/416 responses, servers that ignore Range, expired links, authorization failures, and compressed responses.
- [AUDIT] Test background recovery after suspension and app termination/relaunch on the target iPhone.
- [PENDING] Download search, filter, and rename.
- [PENDING] Better per-host connection tuning only if tests show a measurable benefit.

### 1C. File integrity and storage
- [DONE] Validate known part lengths, merged total byte count, HTTP status, and missing part files.
- [DONE] Owner confirms final downloaded file works correctly in practical use (functional integrity PASS; no trusted SHA-256 comparison).
- [IN CODE] Exact Content-Range validation and remote-object validator checks are pushed; build/device verification pending.
- [DONE] Owner confirms final file works correctly in practical use.
- [PENDING] Optional trusted source checksum comparison when one is available; not required to claim functional integrity PASS.
- [PENDING] Consider displaying/exporting SHA-256 for diagnostics. A locally calculated hash alone does not prove correctness without a trusted source hash.
- [DONE] Store completed files in Documents/Downloads and expose them through Files.
- [AUDIT] Verify cleanup of stale part, resume, and temporary files.

### 1D. Browser download integration
- [DONE] Page attachments/non-displayable responses handled by WebKit.
- [DONE] Long-press link menu: Open in New Tab, Download Link, Copy Link.
- [DONE] Long-press image: Download Image (main frame; extension fallback may save as JPG).
- [DONE] Clipboard direct-link detection with a setting to disable it.
- [AUDIT] blob:/JavaScript-generated links and sub-frame downloads remain unsupported or incomplete.
- [PENDING] Broader download support only where technically reliable and safe.

### 1E. HLS downloads
- [DONE] Detect visible HLS playlists and show quality/stream selection.
- [DONE] Multi-stream HLS selector and segmented download path.
- [AUDIT] HLS remains a separate path; currently foreground-oriented, with transport/container limitations.
- [PENDING] Feasibility study for merging separate audio/video streams into a compatible output.
- [DEFERRED] DRM bypass and universal capture of hidden/blob/MediaSource/DASH streams.

## 2. Media Player and fullscreen
- [DONE] Custom AVPlayer-based player for supported AVFoundation formats.
- [DONE] Playback position memory.
- [DONE] Background audio and Now Playing integration.
- [DONE] Fullscreen/orientation controls in the existing implementation.
- [DONE IN SOURCE — DEVICE TEST PENDING] WKWebView fullscreen handoff, per-tab AVPlayer ownership/reuse, conditional prewarm, page-position continuity, and no simultaneous page/native audio.
- [DONE IN SOURCE — DEVICE TEST PENDING] Picture in Picture, external subtitle loading (.srt/.vtt), horizontal swipe-to-seek, swipe brightness/volume, and long-press 2× playback.
- [DEVICE TEST PENDING] Interruptions, audio-route changes, lock screen, background/foreground, rotation, PiP, subtitles, speed, close/reopen and return-to-page.
- [DEFERRED] Unsupported codecs and DRM-restricted playback guarantees.

## 3. Browser UI, settings, and experience
- [DONE] Native purple design system, light/dark/system theme, start page, address bar, bottom toolbar.
- [DONE] Search engine selection, address suggestions, bookmarks, history, share, find on page.
- [DONE] Browser menu, settings hub, Toolbox, downloads list, tab overview.
- [DONE] Per-site controls: desktop site, zoom, JavaScript, popup guard, ad blocking, reset.
- [IN CODE] Start-page search suggestions from local bookmarks/history.
- [PENDING] Settings overview of all customized sites.
- [PENDING] Screen-by-screen polish of address bar, toolbar, menu, tabs, downloads, and start page.
- [PENDING] Accessibility pass: Dynamic Type, VoiceOver, contrast, keyboard behavior, minimum 44 pt controls.
- [AUDIT] Dark-page force filter and desktop-site behavior across varied sites.

## 4. Advanced tab management
- [DONE] Multiple independent WKWebView tabs and tab switcher.
- [DONE] Restore saved tab state as currently implemented.
- [DONE] Popup child/opener tracking and close behavior.
- [DONE] Swipe-to-close in tab overview.
- [IN CODE] Address-bar gestures and long-press actions; device confirmation pending.
- [AUDIT] Verify popup flows, close-all, background loading, restore, and active downloads when tabs close.
- [PENDING] Tab grouping/organization, only after memory and WebView lifecycle measurements.

## 5. Privacy and security
- [DONE] Clear history and cookies/site data controls.
- [DONE] Per-site JavaScript and popup/redirect controls.
- [DONE] Ad-blocking per-site control and automatic-download guard.
- [AUDIT] Userscript bridge security: scripts currently run in page world; evaluate named WKContentWorld isolation and dedicated native message handlers.
- [AUDIT] Validate message origin/world, webView identity, script ID, enabled state, and native authorization for every privileged bridge call.
- [AUDIT] Preserve GM API compatibility and explicitly document unsafeWindow limitations.
- [PENDING] Privacy dashboard and more granular cookie/site-data controls if useful.
- [DEFERRED] Private tab (previously dropped), custom system-wide DNS, security features that require risky new app extensions.

## 6. Ad blocker
- [DONE] WKContentRuleList-based blocker with downloadable lists, fallback list, scheduled updates, and per-site allowlist.
- [DONE] Third-party filtering and ad-slot hiding in current implementation.
- [AUDIT] Measure filter compilation time, memory, false positives, and site breakage.
- [PENDING] Block unknown ad-domain target=_blank taps with safe native URL checks while preserving sign-in, payment, downloads, and user-initiated links.
- [PENDING] Optional blocked-request statistics and custom rules if maintainable.

## 7. Userscripts and website controls
- [DONE] Userscript manager, install/edit/delete/enable controls, matching rules, run-at timing, @require handling.
- [DONE] Existing GM bridge APIs for storage, requests, downloads, tabs, menu commands, styles, and logging.
- [AUDIT] Per-userscript WKContentWorld isolation and bridge hardening before expanding privileged APIs.
- [PENDING] Improve @require readiness and failure reporting.
- [PENDING] Evaluate @resource / GM_getResourceText, missing GM APIs, and per-site script controls.
- [AUDIT] Compatibility tests across main frame, iframes, SPA navigation, and multiple tabs.
- [DEFERRED] Do not promise synchronous unsafeWindow equivalence or unsupported APIs without a safe design.

## 8. Browser tools
- [DONE] Find on page, share, link/image context actions.
- [IN CODE] Save page as PDF and visible-viewport screenshot; device confirmation pending.
- [IN CODE] Start-page local search suggestions; device confirmation pending.
- [PENDING] Translation, only after privacy, offline/online behavior, and implementation cost are assessed.
- [AUDIT] Screenshot/PDF output, naming, Downloads integration, and limitations on video/DRM content.

## 9. Backup and restore
- [PENDING] Versioned JSON export/import for bookmarks, history, userscripts, and settings through the Files picker.
- [PENDING] Validate imported data, preview changes, handle duplicates, and support rollback.
- [DEFERRED] Do not include downloaded media in settings backup by default.

## 10. Stability, performance, and release readiness
- [AUDIT] Full regression across startup, navigation, tabs, downloads, HLS, player, ad blocker, userscripts, settings, storage, and notifications.
- [PENDING] Profile memory, battery, thermal behavior, startup time, and large-file handling on the target iPhone.
- [PENDING] Accessibility, localization, data migration, crash recovery, and cleanup pass.
- [PENDING] Final release checklist and a known-limitations document.

## Explicitly out of scope unless the owner changes direction
- App Store distribution and signing secrets in GitHub.
- Widget / Live Activity extension targets.
- Custom system-wide DNS.
- DRM circumvention.
- Universal hidden-stream capture.
- Guaranteed page-download recovery after force-quit.
- Unsupported codec promises.

## Current execution order
1. Finish Phase 1 download reliability: WKDownload edge cases, then direct URLSession multipart audit and integrity checks.
2. Verify currently coded tab gestures, PDF/screenshot, start-page suggestions, and network auto-resume.
3. Settings customized-sites overview; backup/restore; download search/filter/rename.
4. Media-player extras and HLS muxing feasibility.
5. Userscript bridge security, then privacy/ad-blocker improvements.
6. UI/accessibility, tab lifecycle, browser tools, and full regression.

Source of truth for status: `PROJECT_STATUS.md`, `MASTER_CHECKLIST.md`, `DEVELOPMENT_ROADMAP.md`, and `WORK_LOG.md`.
