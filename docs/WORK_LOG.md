# NovaSurf — Development Work Log

Chronological implementation record. Status labels: PREPARED, PUSHED, CI PASS, DEVICE PASS, BLOCKED, REJECTED.

## 2026-12-21 — Premium Player Batch 7: portrait-first orientation + swipe-down dismissal

Branch: `feat/ui-ux-premium`
Code commit: `bc0fb0f076daeedd97db01edf7e70a5b3977bcd2`
Parent: `22c4e42da34d4c30b1103e1bb78f035265bfb236`
Source diff: only `EyeLoader/Player/MediaPlayerView.swift` (+133/−37), independently checked against the branch head.

### Changes
- [x] Player entry requests portrait first and records the orientation shape present when the player opened.
- [x] In-player orientation button toggles portrait/landscape and reflects the current screen shape.
- [x] Player exit requests restoration of the entry orientation shape when it differs.
- [x] Center-zone downward swipe dismisses the player; left/right side zones remain for brightness/volume adjustment.
- [x] Existing seek bar/drag-to-seek, ±10 s controls, double-tap seeking, speed and external SRT/WebVTT subtitle integration remain in the Player source.

### Verification
- [x] GitHub branch HEAD, parent, commit message and changed-file list verified.
- [x] Source diff reviewed; no source files beyond MediaPlayerView.swift changed in this commit.
- [ ] XcodeGen + iOS Release build: not verified.
- [ ] iPhone device tests: pending. Check portrait-first behavior, both orientation directions, restoration on exit, playback continuity, center/side swipe boundaries, cancelled drag, control/scrubber hit testing, seek/double-tap, subtitles, speed, background audio and Now Playing.

### Risks / boundaries
- A cancelled SwiftUI drag may not reach the normal end handler; test that the player never remains offset.
- Entry-landscape followed by physical device rotation before exit may expose an orientation-restoration edge case.
- System volume adjustment relies on locating the slider inside MPVolumeView; validate on device and do not claim public direct-volume control.
- Source commit is not evidence of a successful build or device test.

### Documentation follow-up
- [x] Synchronized CHANGELOG, MASTER_CHECKLIST, PROJECT_STATUS, PROJECT_MAP, PROJECT_NOTES, DEVELOPMENT_ROADMAP, AI_WORKFLOW_CHECKLIST and this work log in a separate documentation-only commit.

### Next
Owner-triggered build and Player device regression; fix only confirmed defects in a small follow-up batch.


## 2026-12-20 — Batch 001: WKDownload resume + project control

Branch: fix/webkit-download-resume
Code commit: 8af9550b465a8dbc1a076ce006fd7584710aaec8
Baseline: main / 8360e0d58a04ca6fa6c69af60f9711e96295a3ee
Trigger: owner-reported failure on NovaSurf 0.3.3 (36): 900.36 MB page-triggered .m4v interrupted by Airplane Mode; WebKit reported network lost; Retry restarted at 0%.

### Source findings
- WebDownloadHandler previously ignored didFailWithError resumeData and deleted the temporary directory.
- DownloadManager.resume converted WebKit rows to normal URLSession, potentially losing cookies, referer, POST body, and one-time URL context.
- Resume data must stay outside items.json. URLSession multipart and HLS are separate paths.

### Changes
- [x] Capture optional resume data from WKDownload.cancel and delegate failure callbacks.
- [x] Store WebKit resume data separately from items.json and resume through the originating WKWebView.
- [x] Reattach WKDownloadDelegate and preserve the original expected entity size.
- [x] Use unique temporary destinations and clean stale temp directories.
- [x] Retain at most three WebViews; older resume records are evicted to bound memory.
- [x] Keep HLS separate and preserve a fresh URLSession fallback when WebKit cannot resume.
- [x] Add roadmap/work log and synchronize status, checklist, changelog, notes, and source map.

### Verification
- [x] Swift frontend syntax parse passed for all Swift source files.
- [ ] XcodeGen + iOS Release build (requires macOS GitHub Actions).
- [ ] iPhone Airplane Mode interruption, Pause/Resume, repeated interruption, Remove, background, relaunch, final file size/openability.

### Boundaries and risks
- Apple documents WKWebView.resumeDownload(fromResumeData:) for failed or canceled downloads. The original WebView is retained while a resume token is available; retention is bounded to three records.
- This design does not promise resume after process death/relaunch; stale WebKit resume files are discarded on app launch.
- WebKit may return nil resume data. A fresh URLSession fallback may fail for one-time, cookie-bound, or POST-only links.
- Syntax parsing is not an iOS build; actual transfer continuity requires device tests.

### Next batch
1. Build the feature branch through the manual unsigned IPA workflow and test the matrix above.
2. If successful, audit normal URLSession multipart Range/206 behavior, merge, and background relaunch.
3. If unsuccessful, fix the failing WKDownload lifecycle case before moving to another feature.

## 2026-12-20 — Premium UI Batch 6: settings row consistency

Branch: feat/ui-ux-premium
Code commit: 76f9ad11bc9bcc44b7a8c0010c8a53eafc9e0f16
Documentation follow-up: PROJECT_MAP update (separate commit).

### Changes
- [x] Applied the shared `.novaRows()` surface style to all six Ad Blocking sections and all three Toolbox sections.
- [x] Aligned filter-list subtitle typography and secondary text color with existing Theme tokens.
- [x] Preserved settings keys, defaults, actions, bindings, dialogs, and section copy.

### Verification
- [x] Reviewed the complete GitHub commit diff; only AdBlockSettingsPage.swift and ToolboxSettingsPage.swift changed.
- [x] Confirmed `Theme.Typo.footnote` is declared as SwiftUI `Font` and `Theme.textSecondary` as SwiftUI `Color`.
- [ ] Xcode build and Dark/Light mode iPhone visual checks remain pending.

### Documentation
- [x] Added the Player directory and the AdBlock/Toolbox settings pages to PROJECT_MAP.md.
- [ ] Full UI branch regression and build remain pending.

## 2026-12-20 — Premium UI batches 1–6 + player subtitles/controls (checkpoint)

Branch: feat/ui-ux-premium (source commits 5eadec4 → 76f9ad1; entry added on top of d16d404)
Scope: UI/visual work plus external subtitle support in the player. No download-engine, userscript or architecture changes.

### Source commits
- 5eadec4: design tokens (Theme.Space / Radius / Typo, status colors) + shared components (`Theme/Components.swift`).
- 334c80e: start page redesign + address bar polish.
- 03b2583: grouped browser menu; Library with counts, search, day-grouped history.
- 16d5cce: Downloads list presentation only (grouped sections, tinted tiles, gradient progress, swipe actions; no engine/API change).
- f634029: Settings hub brand card, icon tiles, consistent row styling, About page, outdated player footer fixed.
- 972a474 + 54455e3: NovaSubtitle SRT/WebVTT parser, timeline, delay controller, overlay (`Player/PlayerSubtitles.swift`); wired into `MediaPlayerView` with CC menu, external .srt/.vtt file import, overlay and delay (±0.5 s, reset). External files only; no website subtitles.
- 56d5770: player controls restyle: glass buttons, custom scrubber with time bubble and VoiceOver adjust (±10 s), gradient play button, audio-only artwork.
- 76f9ad1: Batch 6, see entry above.

### Verification status
- SOURCE COMMITTED: yes, all commits above.
- Swift syntax parse: not recorded for these commits.
- XCODE BUILD NOT VERIFIED: no build result exists for these commits.
- IPHONE DEVICE TEST PENDING: Light/Dark appearance, subtitle loading/display/delay, scrubber drag and time bubble, control auto-hide, layout of all redesigned screens.

### Boundaries
- Not claimed: player fully tested, UI phase complete.
- Download Reliability and tab-management status are unchanged and tracked in their own records.

### Next
Build and device-test these commits, then choose the next player task (swipe brightness/volume, long-press 2x, Picture in Picture feasibility).


## 2026-12-24 — NovaSurf brand theme alignment + iOS AppIcon

Branch: `feat/ui-ux-premium`

### Changes
- [x] Added centralized semantic brand tokens for blue, cyan, violet and gold in `Theme/AppTheme.swift`.
- [x] Updated the Settings hub icon palette to use semantic NovaSurf theme tokens instead of unrelated system colors.
- [x] Updated Start Page shortcut accents to use the shared brand palette.
- [x] Updated stale purple-branding comments to describe the NovaSurf ocean palette.
- [x] Replaced `EyeLoader/Assets.xcassets/AppIcon.appiconset/icon-1024.png` with the new NovaSurf globe-and-wave artwork (1024×1024 PNG); existing `Contents.json` already references this filename.

### Verification
- [x] Local PNG inspected; PNG format and 1024×1024 dimensions confirmed.
- [x] GitHub branch ref updated with the AppIcon asset and verified commit.
- [ ] Xcode/iOS Release build not run.
- [ ] iPhone Home Screen icon, Settings screens, Start Page and light/dark visual regression pending.

### Files
- `EyeLoader/Theme/AppTheme.swift`
- `EyeLoader/Views/SettingsView.swift`
- `EyeLoader/Browser/StartPageView.swift`
- `EyeLoader/Theme/Wallpaper.swift`
- `EyeLoader/Assets.xcassets/AppIcon.appiconset/icon-1024.png`

### Boundary
This batch aligns the shared palette and the named surfaces above. It is not a claim that every screen has passed a full visual audit or device test. Continue auditing remaining UI surfaces for stray hard-coded colors and inconsistent spacing before marking the overall UI/UX phase complete.


## 2026-12-25 — Privacy Batch 001: URL tracking parameter cleanup

Branch: `feat/privacy-tracking-protection`  
Base: `d32d2984fdc8f4327ba19ba2904788e6132c2fbb` (`feat/ui-ux-premium`)  
Commits:
- `caa85c0074b1c253f32f0b9cfc14a2bda018a16a` — add `TrackingProtection.swift`
- `2806882b9fbd47d1bdda69cb8dbd63b69ab48e07` — apply cleanup to browser navigation

### Changes
- [x] Add a centralized URL cleaner for common campaign identifiers and all `utm_*` parameters (case-insensitive).
- [x] Apply it in the navigation delegate to typed, new-tab, restored-tab and page-initiated main-frame HTTP(S) GET navigations.
- [x] Intercept main-frame HTTP(S) GET navigations and reload only when tracking parameters are removed.
- [x] Preserve ordinary query parameters, repeated ordinary parameters and URL fragments.
- [x] Leave POST navigations and downloads already identified by WebKit's `shouldPerformDownload` signal untouched; preserve recognized signed URLs to avoid invalidating request signatures.
- [x] Keep existing EasyPrivacy/content-blocker behavior; do not create a duplicate tracker filter engine.

### Verification
- [x] Isolated Swift 6.2 test harness passed eight URL cases: mixed UTM + fbclid, case-insensitive matching, tracking-only query removal, normal query + fragment preservation, non-HTTP scheme unchanged, and AWS/Google/token-signed URLs left completely unchanged.
- [x] Reviewed the exact BrowserTab integration point: the WKNavigationDelegate preferences navigation callback, which also receives typed and restored loads.
- [ ] Full XcodeGen / iOS Release build — not run.
- [ ] iPhone test — not run.
- [ ] Confirm navigation edge cases on device: redirect chain, target=_blank, POST form, signed URLs, history/back-forward and restored sessions.

### Scope boundary
This is tracking-parameter cleanup, not comprehensive anti-fingerprinting. It does not spoof canvas/audio/font fingerprints, block every tracking technique, or guarantee removal from redirects that are not surfaced as a main-frame navigation action.

### Next task
Complete the device-safe design and implementation for item #2: per-site camera, microphone, location, JavaScript and autoplay permissions. Extend the existing `SiteSettings` model; do not create a parallel settings store.


## 2026-12-25 — Per-site camera and microphone permissions

- Added origin-scoped camera, microphone and location choices (Ask / Allow / Block) to `SiteSettingsStore`.
- Added Site Settings controls and the iOS 15+ WKWebView media-capture delegate callback.
- Added the public geolocation delegate callback with iOS 27.0 availability gating; earlier iOS versions show the native/system prompt state instead of a nonfunctional per-site selector.
- Deny camera/microphone/geolocation requests from cross-origin frames; a subframe cannot inherit the top-level site's permission.
- Added `NSCameraUsageDescription`, `NSMicrophoneUsageDescription` and `NSLocationWhenInUseUsageDescription` to the XcodeGen project configuration.
- Per-site autoplay remains pending because the supported autoplay setting is on `WKWebViewConfiguration` and cannot be changed per navigation through `WKWebpagePreferences`; do not fake this with a JavaScript shim.
- No Xcode/iOS build or device test has been run yet.


## 2026-12-25 — HTTPS upgrade slice

Branch: `feat/https-upgrade`

### Changes
- Added the opt-in `Prefer HTTPS` setting under Settings > Privacy & Data > Connection security.
- Upgrades main-frame HTTP GET navigations to HTTPS and removes an explicit port 80 while preserving custom ports.
- Runs existing tracking-parameter cleanup on the upgraded URL in the same navigation-policy pass.
- Leaves POST requests and WebKit-recognized downloads untouched.
- Does not silently downgrade to HTTP after an HTTPS failure.
- Added the preference to Reset Settings.

### Boundaries
- This is a main-frame navigation upgrade, not a complete HTTPS-Only enforcement layer for every subresource or redirect.
- Phishing reputation checks and warning UI are not implemented; no threat feed is claimed.
- HTTP-only sites may fail while the setting is enabled; the user can disable Prefer HTTPS.
- No Xcode/iOS build or iPhone device test has been run.


## 2026-12-25 — Pinned tabs, first implementation slice

Branch: `feat/pinned-tabs` (based on `feat/https-upgrade`)

### Changes
- Added per-tab observable pin state.
- Added Pin / Unpin context-menu actions to grid and list tab-switcher layouts, plus a visible pin indicator.
- Pinned tabs move to the beginning of the tab order; unpinned tabs move to the end of the regular-tab section.
- Persisted pin state inside the existing saved-session structure. The optional Codable field keeps older saved sessions compatible.
- Prevented pinned tabs from closing through close controls, swipe-to-close, and the browser's programmatic close callback.
- Changed Close All to preserve pinned tabs and close only regular tabs.
- Restored pin state for URL-backed tabs and blank start-page tabs.

### Verification boundary
- Source changes and branch diff are committed.
- No Xcode/iOS build or iPhone device test has been run.
- Memory suspension is not included; it remains a separate follow-up after the pin behavior is built and exercised on device.


## 2026-12-25 — Recently Closed tabs, first implementation slice

Branch: `feat/recently-closed-tabs` (based on `feat/pinned-tabs`)

### Changes
- Added a persistent `RecentlyClosedTab` Codable snapshot (HTTP(S) URL, title, start-page state, close timestamp).
- Loaded the Recently Closed list independently from the open-tab session at startup.
- Recorded individually closed unpinned tabs and capped the list at 20 entries.
- Added Undo Close Tab and a Recently Closed submenu to the tab switcher's More menu.
- Restore creates a fresh BrowserTab and reloads its saved URL; it does not claim to restore WebKit history or transient page state.
- Kept pinned-tab close protection intact. Close All continues to preserve pinned tabs and does not populate Recently Closed.

### Verification boundary
- GitHub source changes are committed on the feature branch.
- No Xcode/iOS build or iPhone device test has been run.
- Item #6 remains In Progress pending build and device regression.


## 2026-12-25 — Suspended Tabs lifecycle assessment

Branch examined: `feat/recently-closed-tabs`

### Findings
- `BrowserTab.webView` is an immutable, non-optional WKWebView used directly by the manager, SwiftUI host, navigation state, userscript bridge, content-rule setup, and media/player integration.
- A genuine memory-saving suspension cannot be achieved by only stopping navigation or removing the view from its superview; the tab continues retaining the WKWebView.
- Safe suspension requires a larger lifecycle refactor: optional/lazy WebView ownership, teardown/recreation of KVO and delegates, reinstallation of scripts and content rules, userscript bridge updates, and explicit policies for active downloads, media playback, and page-state restoration.

### Decision
- Did not add a fake suspension flag or claim memory savings.
- Item #5 remains In Progress until the lifecycle refactor can be implemented and verified.


## 2026-12-25 — Gesture navigation, pull-to-refresh slice

Branch: `feat/browser-gestures` (based on `feat/recently-closed-tabs`)

### Changes
- Added a native `UIRefreshControl` to the WKWebView scroll view.
- Connected pull-to-refresh to the existing `BrowserTab.reload()` path.
- Kept the refresh indicator active through the reload's loading cycle and enabled vertical bounce on short pages.
- Confirmed existing source paths already provide WKWebView back/forward swipe and address-bar horizontal swipe for new/previous tab navigation.
- Documented why Suspended Tabs needs a separate WebView lifecycle refactor rather than a stopLoading-only placeholder.

### Verification boundary
- Source changes and documentation are committed on the feature branch.
- No Xcode/iOS build or iPhone device test has been run.
- Gesture item #7 remains In Progress.


## 2026-12-25 — Reader Mode, first implementation slice

Branch: `feat/browser-gestures`

### Changes
- Added a Reader action to the page menu for HTTP(S) pages.
- Added a text extractor that prefers article/main content and removes common non-content elements from a cloned DOM before collecting headings, paragraphs, quotes, and list text.
- Added a native text-first Reader sheet with title, source host, readable typography, and scroll support.
- Extraction is limited to 250 blocks and stale results are discarded if the page URL changes before completion.

### Boundaries
- This is a heuristic extractor, not a full Readability parser; complex pages may be incomplete.
- No Xcode/iOS build or iPhone device test has been run.
- Item #8 remains In Progress.


## 2026-12-25 — Reader Mode controls

Branch: `feat/browser-gestures`

### Changes
- Added in-reader text-size controls with a bounded 15–26 pt range.
- Added System, Light and Dark appearance selection scoped to the Reader presentation.
- Preserved the source webpage and the existing sheet-dismiss behavior.
- Updated the feature status table to reflect the already-committed pull-to-refresh and Reader implementation.

### Verification boundary
- Source and documentation changes committed.
- No XcodeGen/iOS build or iPhone device test has been run.
- Reader extraction remains heuristic; complex pages may still produce incomplete content.


## 2026-12-25 — User-Agent presets integrated

Branch: `feat/browser-gestures`

### Changes
- Ported the completed User-Agent preset implementation into the current feature branch without replacing newer BrowserSettings, BrowserTab or SettingsPages work.
- Added Default Safari, Chrome on iOS, Firefox on iOS and Desktop Safari choices in General settings.
- New tabs capture the selected preset; Desktop Mode takes precedence and restores the selected mobile preset when disabled.
- Added the setting to Reset Settings.
- Corrected the status inventory to mark item #10 In Progress rather than Missing.

### Remaining scope
- User-entered custom User-Agent and per-site overrides/persistence are not implemented.
- Profile version strings have not been live-validated.
- No XcodeGen/iOS build or iPhone runtime test has been run.


## 2026-12-25 — Per-site custom User-Agent

Branch: `feat/browser-gestures`

### Changes
- Extended the existing Codable SiteSettings record with an optional per-site custom User-Agent.
- Added a custom User-Agent text editor to Menu > Site; blank inherits the General preset, and input is trimmed/capped at 512 characters.
- Applied the per-site value during main-frame navigation policy.
- Desktop content mode takes precedence and uses Desktop Safari; Mobile mode uses the per-site custom string or the tab's captured global preset.
- Reset this site clears the custom value together with the rest of its settings.

### Verification boundary
- Source and documentation committed.
- Older site-setting records remain compatible through the optional Codable field.
- No XcodeGen/iOS build or iPhone device test has been run; User-Agent strings and live site behavior remain unverified.


## 2026-12-25 — Player speed range extended to 4x

Branch: `feat/browser-gestures`

### Changes
- Extended the playback speed menu to 4.0x.
- Added 1.75x, 2.5x, 3.0x and 3.5x options.
- Kept the existing AVPlayer rate controller, double-tap seek and subtitle implementation unchanged.

### Verification boundary
- Source and documentation committed.
- No XcodeGen/iOS build or iPhone runtime test has been run.
- Verify high-rate playback stability, audio pitch, buffering and subtitle synchronization on device.
