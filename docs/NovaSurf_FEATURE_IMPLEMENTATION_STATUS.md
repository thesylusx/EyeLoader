# NovaSurf — Full Feature Implementation Status

**Repository:** `thesylusx/EyeLoader`  
**Current integration branch:** `integration/download-stability` (download reliability candidate); cumulative browser feature work remains on `feat/browser-gestures`  
**Baseline commit:** `d32d2984fdc8f4327ba19ba2904788e6132c2fbb`  
**Status date:** 2026-12-25

Statuses distinguish source implementation from build and iPhone verification. `Done` means the requested feature is already represented in the project; it does not automatically mean every device edge case has been retested. `In Progress` means part of the requested behavior exists, or a source implementation is underway, but the complete requirement is not yet verified.

## 24-item status inventory

| # | Feature | Status | Evidence / gap |
|---:|---|---|---|
| 1 | Tracking protection: remove `utm_*`, `fbclid`, and known campaign parameters | IN PROGRESS | EasyPrivacy tracker filtering already exists. New `TrackingProtection.clean(_:)` source removes known campaign parameters in the main-frame HTTP(S) GET navigation policy, including typed, new-tab and restored navigations. URL cleanup has isolated test coverage; iOS build/device test remains. This is not anti-fingerprinting. |
| 2 | Per-site camera, microphone, location, JavaScript and autoplay permissions | IN PROGRESS | Exact-origin camera/microphone Ask-Allow-Block storage and Site Settings controls are implemented; media-capture delegate is iOS 15+. Geolocation delegate/control is gated to iOS 27+. Cross-origin frames are denied. Per-site autoplay remains unresolved because WebKit exposes the setting at WKWebViewConfiguration scope, not per navigation. Build/device verification remains. |
| 3 | HTTPS-Only mode and phishing guard | IN PROGRESS | Added opt-in Prefer HTTPS setting: main-frame HTTP(S) GET navigation policy upgrades HTTP to HTTPS, removes explicit port 80, and then applies tracking cleanup. POST and WebKit-recognized downloads are excluded; no automatic downgrade is performed. A maintained phishing-reputation source, warning UI, and build/device verification are still missing. |
| 4 | Tab Groups / Workspaces | IN PROGRESS | PR #3 contains group create/rename/reorder/collapse/move/delete and persistence source. Run #41 built an IPA; real-device group/session regression remains pending. |
| 5 | Pinned tabs and suspended tabs | IN PROGRESS | Pin/unpin state, pinned-first ordering, session persistence (including old-session decode compatibility), and close protection are implemented in the tab manager/switcher. Close All preserves pinned tabs. Memory suspension is not implemented; build/device verification remains. |
| 6 | Reopen closed tab / undo close / closed-tab history | IN PROGRESS | PR #3 adds persistent Recently Closed snapshots (up to 20). Build succeeded in Run #41; device restore/order/group behavior remains pending. |
| 7 | Gesture navigation: back/forward, address-bar tab switching, pull-to-refresh | IN PROGRESS | Existing WKWebView back/forward and address-bar tab gestures are retained. A native UIRefreshControl is connected to BrowserTab.reload() and waits for the loading cycle to finish. Build/device regression remains pending. |
| 8 | Reader mode | IN PROGRESS | Page-menu Reader action, heuristic article extraction and a native text-first reading sheet are implemented. Added adjustable text size (15–26 pt) and System/Light/Dark appearance controls. Extraction quality, accessibility/layout checks, build and device verification remain. |
| 9 | Force Dark Mode for webpages | DONE | Per-tab `Dark page` / `forceDark` filter exists and is injected on subsequent page loads. Optional improvement: persist the choice per site and improve inversion exclusions. Do not duplicate it. |
| 10 | Custom User-Agent switcher | IN PROGRESS | Added General > User-Agent presets (Default Safari, Chrome on iOS, Firefox on iOS, Desktop Safari) for new tabs, plus a per-site custom User-Agent field in Site Settings. Per-site Desktop/Mobile content mode determines whether Desktop Safari overrides the custom/preset string. Custom values persist by site and are capped at 512 characters. Live UA-version validation, build and device verification remain. |
| 11 | Background audio + native Picture in Picture | IN CODE — NOT BUILT | Native AVPlayer uses the playback audio session, Now Playing / remote controls and the app's audio background capability. Native PiP is implemented and follows Settings > Player & Media > Picture in Picture. Exact build and iPhone background/PiP verification remain. |
| 12 | Native player controls, speed, gestures and external subtitles | IN CODE — NOT BUILT | Candidate includes 0.5x–4x speed, double-tap ±10 s, press-and-hold 2x, horizontal swipe-to-seek with live preview, custom scrubber, brightness/volume gestures, orientation/portrait-first entry, swipe-down close, external SRT/WebVTT import/overlay/delay, and buffering/retry handling. Build and device regression remain. |
| 13 | HLS (.m3u8) video/audio quality selector | IN PROGRESS — SEPARATE DOWNLOAD TASK | HLS parsing, multi-stream detection and quality selection exist. Audio rendition selection/merging and download output behavior need separate feasibility and regression work. This is not a Native Player UI blocker; AVPlayer manages HLS playback adaptation itself. |
| 14 | Audio-only mode | NOT IN APPROVED MASTER FEATURE SCOPE | The approved Master Feature List does not define a video-to-audio-only mode. Native audio streams already use the AVPlayer audio presentation; do not treat a separate video-to-audio-only toggle as a pending Native Player requirement. |
| 15 | Pause/resume and multi-threaded downloads | IN PROGRESS | Ported the download-reliability source from Draft PR #2 into `integration/download-stability` based on current main: in-place background-task suspension/resume, task identity isolation, ETag/Last-Modified + If-Range, strict Content-Range/206/416 checks, completed-part size validation, and stale artifact cleanup. Xcode build and iPhone interruption/integrity matrix remain pending. |
| 16 | Wi-Fi-only downloads and download speed limit | MISSING | No verified Wi-Fi-only policy or configurable bandwidth cap is present. |
| 17 | Built-in file viewer and ZIP/RAR/PDF/media archive handling | IN PROGRESS | Quick Look preview and the NovaSurf media player exist; PDF viewing is available through system preview. ZIP/RAR/7z extraction and in-app archive browsing are not implemented/verified. |
| 18 | Batch downloader and media sniffer | IN PROGRESS | Page media detection/sniffing and Downloads multi-select actions exist. A complete multi-URL batch-add/queue workflow is not confirmed. |
| 19 | Per-site userscript toggle and automatic updates | IN PROGRESS | Userscript engine, global enable switch, `@match`/`@exclude`, and GM APIs exist. Per-site script enable controls and a safe update scheduler are not confirmed. |
| 20 | User-managed custom CSS injector | MISSING | The userscript runtime exposes `GM_addStyle`, but a native CSS rule manager with per-site storage/toggle is not present. These are not equivalent features. |
| 21 | Lightweight DevTools / Inspect Element (console, DOM/CSS, network) | MISSING | No native inspect/console/network panel is present in the inspected source. |
| 22 | Full-page screenshot and PDF export | IN PROGRESS | PDF export uses WebKit page PDF generation for the scrollable page. Screenshot currently captures the visible viewport only, not the full page. |
| 23 | Built-in translation and advanced find-in-page | IN PROGRESS | Native WebKit find navigator exists. Built-in page translation is not present; enhanced find controls/results remain to be assessed. |
| 24 | Backup and restore (JSON / iCloud) | MISSING | Existing session persistence is not a portable backup. JSON export/import for bookmarks, history, scripts, settings and site rules is not implemented. iCloud sync is also absent. |

## Explicitly excluded

- Custom DNS: DoH / DoT — EXCLUDED by owner.
- Face ID / Passcode app lock — EXCLUDED by owner.

Do not add either item to the implementation backlog.

## Implementation order

Work one feature at a time. Do not begin the next item until the current item has source review, build verification when authorized, updated documentation, and its required device-test plan.

1. **#1 Tracking parameter cleanup** — finish tests and verify top-level navigation, restored tabs, new-window links, POST requests and signed download URLs are not broken.
2. **#2 Per-site permissions** — extend the existing `SiteSettings` model and sheet; use only WebKit permission APIs that are actually available on the deployment target. Document iOS limitations, especially geolocation.
3. **#3 HTTPS-only and phishing guard** — implement HTTPS upgrade/fallback policy separately from reputation-based phishing warnings; do not claim a complete phishing database without a maintained source.
4. **#4 Tab Groups** — complete PR #3 device regression and stable persistence; do not rebuild the group manager.
5. **#5 Pinned/suspended tabs** — add pin persistence first; implement memory suspension only with explicit lifecycle safeguards and measurable memory benefit.
6. **#6 Recently Closed** — verify restore order, original group fallback, 20-entry cap and relaunch behavior.
7. **#7 Gestures** — retain existing gestures; add pull-to-refresh without stealing horizontal navigation/player gestures.
8. **#8 Reader mode** — add a readable-content extraction pipeline, reader typography controls and a safe original-page return path.
9. **#9 Force Dark Mode** — no duplicate implementation; consider per-site persistence and compatibility fixes only.
10. **#10 User-Agent switcher** — presets + custom value, per-site persistence, reload behavior and reset.
11. **#11 Background audio** — preserve current audio-session implementation; regression-test lock screen, app background, calls/interruption and return to foreground.
12. **#12 Player controls** — extend speed choices through 4.0x; preserve existing double-tap seek and SRT/VTT parser/controller.
13. **#13 HLS quality** — inspect variant/audio rendition association; add audio-language/default selection and safe muxing only after feasibility and format validation.
14. **#14 Audio-only** — expose an explicit mode for supported streams; do not imply video codecs can always be converted to audio.
15. **#15 Download engine** — complete the existing multipart and WKDownload recovery branches; preserve separate download paths and test file integrity.
16. **#16 Network policy** — Wi-Fi-only queue policy and throttling that applies consistently to each active transfer.
17. **#17 File handling** — keep Quick Look/media playback; add safe ZIP/RAR/7z extraction with path traversal and archive-bomb protections.
18. **#18 Batch download** — multi-URL queue/import, deduplication, per-item validation and existing media sniffer integration.
19. **#19 Userscript controls** — per-site script toggles and opt-in update checks with version/hash validation; do not silently overwrite scripts.
20. **#20 CSS injector** — native per-site CSS store, enable/disable, preview, reset and injection lifecycle.
21. **#21 DevTools** — explicitly opt-in developer panel, scoped to the active tab, with console/DOM/CSS/network visibility and no privileged bridge exposure.
22. **#22 Page capture** — keep PDF export; implement stitched full-page screenshot with lazy-load/very-long-page limits.
23. **#23 Translation/find** — add translation through a privacy-conscious provider strategy; improve find navigation/highlighting without replacing native WebKit support blindly.
24. **#24 Backup/restore** — versioned JSON schema, validation/preview, atomic restore/rollback and optional iCloud only if supported and explicitly configured.

## Implementation note — item #1

The first implementation is on `feat/privacy-tracking-protection`:
- Added `EyeLoader/Browser/TrackingProtection.swift`.
- Updated `BrowserTab.load(_:) `, restored-tab loading and main-frame GET navigation policy.
- Known campaign parameters and all `utm_*` keys are removed case-insensitively.
- POST requests and WebKit downloads already recognized by WebKit's navigation-action policy are left untouched.
- Non-tracking query items, duplicate ordinary query items and fragments are retained.
- Isolated Swift URL-cleaning checks passed; full iOS build and iPhone verification remain outstanding.

## Implementation note — item #2 (camera and microphone slice)

The permission work is on `feat/site-permissions`:
- Added exact-origin (scheme + host + effective port) camera and microphone permission storage to `SiteSettingsStore`.
- Added Ask / Allow / Block controls to the existing Site Settings sheet.
- Added the iOS 15+ `WKUIDelegate` media-capture permission callback. Only top-level requests from the same exact origin are eligible; cross-origin iframe requests are denied.
- Added the public geolocation permission callback behind `@available(iOS 27.0, *)`; the Site Settings location selector is shown only on iOS 27+. Earlier iOS versions retain WebKit's own permission prompt.
- Added camera, microphone and location usage-description strings to `project.yml`.
- Existing per-site JavaScript and pop-up controls remain in the existing store. Per-site autoplay is still pending: WebKit exposes the autoplay requirement on `WKWebViewConfiguration`, not a per-navigation `WKWebpagePreferences` setting, so no unreliable JavaScript workaround was added.
- Full iOS build and device verification have not been run. Item #2 remains In Progress until permission flows and per-site autoplay behavior are resolved and runtime behavior is verified.


## Implementation note — item #3 (HTTPS preference slice)

The first HTTPS-upgrade slice is on `feat/https-upgrade`:
- Added `novasurf.preferHTTPS` as an opt-in setting under Settings > Privacy & Data > Connection security.
- Main-frame HTTP(S) GET navigations are upgraded from HTTP to HTTPS when enabled. An explicit port 80 is removed; custom ports are preserved.
- Tracking-parameter cleanup runs on the upgraded URL in the same navigation interception.
- POST requests and WebKit-recognized downloads are not rewritten.
- No automatic HTTP fallback is attempted after an HTTPS failure. Users can disable Prefer HTTPS for HTTP-only sites.
- This is not a complete HTTPS-Only security boundary: subresource requests and HTTP redirects that WebKit does not expose as main-frame navigation actions are not comprehensively enforced.
- Phishing protection is not implemented. No maintained threat-intelligence feed, reputation check, or phishing warning UI has been added.
- No Xcode/iOS build or iPhone device test has been run. Item #3 remains In Progress.


## Implementation note — item #5 (pinned tabs slice)

The pinned-tab source implementation is on `feat/pinned-tabs`:
- Added observable per-tab pin state.
- Added Pin / Unpin actions to both grid and list layouts in the tab switcher, with a visible pin marker.
- Pinned tabs are moved ahead of regular tabs; unpinning moves the tab to the end of the regular list.
- Pinned state is saved with the existing session payload and restored after relaunch. The new Codable field is optional so older saved sessions remain decodable.
- Pinned tabs cannot be closed by the close button, swipe-to-close, browser back-to-parent close callback, or Close All. Close All removes only regular tabs.
- Start-page tabs also restore their pin state even when they have no saved URL.
- Memory suspension is deliberately not part of this slice. It needs a separate WKWebView lifecycle design so active playback, downloads, forms, and session restoration are not disrupted.
- No Xcode/iOS build or iPhone device test has been run. Item #5 remains In Progress.


## Implementation note — item #6 (Recently Closed first slice)

The first Recently Closed implementation is on `feat/recently-closed-tabs`, based on `feat/pinned-tabs`:
- Added a lightweight Codable snapshot containing the closed tab's HTTP(S) URL, title, whether it was showing the start page, and close time. The snapshot does not retain the original WKWebView.
- Recently Closed entries persist separately from the open-tab session and are loaded at app startup.
- Closing an unpinned tab records a snapshot; the list is capped at 20 entries. Pinned tabs remain protected and are not added because they cannot be closed.
- Added Undo Close Tab and a Recently Closed submenu to the tab switcher's More menu.
- Restoring recreates a fresh tab and loads the saved URL; it does not restore the original page's in-memory state, form contents, or WebKit back/forward history. The old group/parent relationship is not part of this branch's snapshot.
- Close All intentionally remains a bulk-close operation and does not create 20 separate Recently Closed entries.
- No Xcode/iOS build or iPhone device test has been run. Item #6 remains In Progress.


## Implementation note — item #5 (Suspended Tabs architecture checkpoint)

Suspended Tabs has not been implemented. Source inspection on `feat/recently-closed-tabs` found that:
- `BrowserTab` owns an immutable, non-optional `WKWebView` (`let webView`); tab state, navigation delegates, KVO observers, message handlers, userscripts, content rules, and media detection are wired directly to that instance.
- `BrowserContentView` and `BrowserManager` access `tab.webView` directly. The userscript bridge also enumerates live WebViews, and the custom player/media detector are tied to the tab lifecycle.
- A true memory-saving suspension therefore requires a coordinated optional-WebView/lazy-recreation refactor, including observer/delegate teardown and reattachment, script/content-rule reinstallation, bridge registration, download handoff protection, player/audio shutdown policy, and a persisted navigation snapshot.
- Merely calling `stopLoading()` or detaching the view would not release the retained WKWebView and is not accepted as completed suspension.

The work is deferred rather than shipping a misleading or unsafe implementation. It remains In Progress and needs a dedicated lifecycle refactor with build and device regression coverage.


## Implementation note — item #7 (gesture navigation slice)

The first gesture-navigation addition is on `feat/browser-gestures`:
- Added a native `UIRefreshControl` to the WKWebView scroll view for pull-to-refresh.
- Pulling calls the tab's existing `reload()` path, preserving the browser's normal navigation policy and URL handling.
- The refresh indicator remains visible until the WebView reports a loading cycle has started and then ended; short pages allow vertical bounce so the gesture is available there too. The control is disabled on the Start Page.
- Existing navigation gestures remain: WKWebView's built-in back/forward swipe, plus address-bar horizontal swipe to open a new tab or select the previous tab.
- No Xcode/iOS build or iPhone device test has been run. Item #7 remains In Progress pending regression checks and any remaining gesture requirements.


## Implementation note — item #8 (Reader Mode first slice)

The first Reader Mode implementation is on `feat/browser-gestures`:
- Added a Reader action to the page menu for HTTP(S) pages.
- Extracts text from the page's `article`, main landmark, `main`, or body using a read-only JavaScript evaluation; it removes common navigation, form, script, style, iframe, and decorative elements from a cloned DOM before extracting headings and text blocks.
- Displays extracted text in a native, text-first Reader sheet. The original page and its navigation are not replaced.
- Extraction is capped at 250 text blocks and is discarded if the tab navigates before the result returns.
- This is a heuristic first slice, not a full Mozilla Readability-equivalent parser; some complex or script-rendered pages may produce incomplete text or no result.
- No Xcode/iOS build or iPhone device test has been run. Item #8 remains In Progress pending readability tuning and runtime verification.


## Implementation note — item #8 (Reader Mode controls)

Follow-up on `feat/browser-gestures`:
- Added text-size controls to the Reader toolbar, adjustable from 15 to 26 points in one-point steps.
- Added System, Light and Dark appearance choices. System follows the device appearance; Light and Dark are scoped to the Reader sheet.
- Kept the original browser page and tab navigation untouched; Done dismisses the Reader sheet.
- Reader content remains a heuristic extraction from the page DOM, not a full Readability parser. No remote service or page modification is introduced.
- Source committed; no Xcode/iOS build or iPhone runtime test has been run.


## Implementation note — item #10 (User-Agent presets, first integrated slice)

Integrated from the completed Claude feature branch into `feat/browser-gestures`, preserving this branch's newer HTTPS, tab-management, gesture and Reader Mode work:
- Added Default Safari, Chrome on iOS, Firefox on iOS and Desktop Safari presets under Settings > General.
- New tabs capture the selected preset. The default Safari choice leaves WKWebView's built-in User-Agent unchanged.
- Per-tab Desktop Mode explicitly overrides the selected mobile profile with Desktop Safari; switching Desktop Mode off restores the tab's captured preset and reloads the current page through the existing reload path.
- Added the preset key to Reset Settings.
- Chrome/Firefox selections change only the User-Agent string. The browser engine remains WebKit.
- Added per-site custom User-Agent storage to the existing SiteSettings model and a 512-character editor in Menu > Site. Blank values follow the global preset. The effective per-site Desktop/Mobile content mode takes precedence: Desktop uses Desktop Safari; Mobile uses the site custom value or global preset.
- The fixed profile version strings have not been validated against live browser releases. Custom values are user-supplied and may cause some sites to behave unexpectedly.
- Source committed; no Xcode/iOS build or iPhone device test has been run.


## Implementation note — item #10 (per-site custom User-Agent follow-up)

- Extended the existing Codable `SiteSettings` model with an optional custom User-Agent string; older stored site settings remain compatible because the field is optional.
- Added a custom User-Agent editor to Menu > Site. Blank means inherit the General preset; input is trimmed and capped at 512 characters.
- The navigation policy applies the current site's User-Agent before the main-frame navigation is allowed. The effective per-site Desktop/Mobile choice determines precedence: Desktop Safari wins in desktop mode; otherwise the site custom string wins over the tab's global preset.
- Reset this site clears the custom User-Agent with the other site settings.
- Source committed; no Xcode/iOS build or iPhone device test has been run.


## Implementation note — item #12 (playback speed range)

- Extended the existing player speed menu from a 2.0x maximum to 4.0x.
- Added 1.75x, 2.5x, 3.0x and 3.5x choices while retaining the existing 0.5x, 0.75x, 1.0x, 1.25x, 1.5x and 2.0x choices.
- Reused the existing AVPlayer rate controller; no alternate playback engine or subtitle path was introduced.
- No Xcode/iOS build or iPhone runtime test has been run. Audio pitch, buffering and sync at higher rates need device verification.


## Implementation note — item #15 (current-main integration)

The download reliability source from `fix/webkit-download-resume` was ported into `integration/download-stability`, created from current main. The integration changes `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift` only. Direct URLSession pause/resume, unique task identity, range/validator checks, 416 fallback, part-size validation and stale artifact cleanup are included. WKDownload and HLS remain separate paths. No Xcode build or iPhone test has been run; item #15 remains In Progress.


## Continuation note — 2026-12-26

- `integration/download-stability` is 3 commits ahead / 0 behind (diverged after main-only documentation updates) main and changes only the three download source files listed in PR #6. Source review is underway; no Xcode build or iPhone verification has occurred.
- `feat/browser-gestures` is 164 ahead / 33 behind main. Its features remain source-only and must be reconciled and tested as a batch before integration.
- PR #3 Tab Groups remains device-regression pending despite the recorded successful build/install.
- HLS muxing is intentionally deferred. Download reliability and tab-management gates take precedence.


## Download integration candidate — 2026-12-26

The active candidate is Draft PR #6 on `integration/download-stability`, 3 ahead / 0 behind main with exactly three source files changed. It is mergeable but not built or device-tested. PR #4 and PR #2 are closed as superseded, not merged. Do not mark item #15 complete until the exact PR #6 head passes build and iPhone regression.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

## Native Player completion candidate — 2026-12-26

Branch: feat/native-player-completion, created from current main 050f7d6061967da8ccc7fe35089741223c5fa343.

- Retained one AVPlayer model per tab and reused it only when URL + request headers match. Release on tab switch and page navigation.
- Added conditional prewarming: AVPlayerItem preparation occurs while webpage playback continues; only after readiness does the app pause the page and capture its final position. Audio-session activation is deferred until native playback begins.
- Added safe failure/fallback paths to avoid leaving the page paused or starting two audio sources when prewarm/handoff fails.
- Added external SRT/WebVTT subtitle parser/controller integration, file import, overlay, enable/disable and timing delay.
- Added native AVPlayer PiP, respecting the existing PiP setting, and preserved the PiP source layer during background transition.
- Added press-and-hold 2x and retained 0.5x–4x speed, double-tap seek, orientation, scrubber, brightness/volume and swipe-down dismissal.
- Exposed the existing playInApp preference as Settings > Player & Media > Native Player; script injection now refreshes when that setting changes.
- Restricted the native local-file player list to explicitly supported AVPlayer containers; unsupported formats remain available through Quick Look.
- No Aloha player or CSS fullscreen player code was imported. HLS download audio rendition/muxing remains separate.
- Source-only candidate. No Swift syntax check, XcodeGen/iOS Release build, Actions run or owner iPhone test has been performed. Do not merge until exact-head build and device acceptance pass.
