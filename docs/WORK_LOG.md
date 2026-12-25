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


## 2026-12-25 — P0: Tab Switcher close/layout stability

Branch: `fix/tab-switcher-stable-layout`
Baseline: `feat/ui-ux-premium` / `d32d2984fdc8f4327ba19ba2904788e6132c2fbb`

### Source finding
- The Grid inserted a leading `Color.clear` cell whenever the tab count was odd. That changed every card's column when a close changed the count parity (for example, 3 → 2 or 5 → 4).
- A parent-wide implicit animation was attached to the complete tab-ID array, animating all grid reflow at once.
- The tab array itself retains deterministic order; the parity-dependent spacer was the avoidable source of horizontal reshuffling.

### Changes
- [x] Removed the parity-dependent leading spacer. The two-column grid now follows the stable `browser.tabs` order; newest tabs remain in the last/bottom row without forcing every existing card to swap columns.
- [x] Removed the broad parent animation keyed to the entire tab-ID array.
- [x] Made close operations explicitly animate the card's removal in both Grid and List layouts.
- [x] Animated active/selected state locally on each card/row; preserved the accent border and selected accessibility trait.
- [x] Kept the bottom-aligned content frame, existing two-column grid, List view, tab selection, and BrowserManager close behavior unchanged.

### Verification
- [x] Source-level cause identified in `EyeLoader/Browser/TabSwitcherView.swift`.
- [x] Targeted source and documentation changes committed on this fix branch.
- [ ] XcodeGen + iOS Release build: pending (manual workflow_dispatch required).
- [ ] iPhone: 3 → 2, 5 → 4, 10+ tabs; close first/middle/last; Grid/List toggle; portrait/landscape rotation; active border after closing active/non-active tabs.

### Boundary
No claim of build success or device verification until the manual IPA workflow and iPhone tests complete.


## 2026-12-25 — Theme consistency batch 1

Branch: `fix/tab-switcher-stable-layout`
Parent: `1b91354c2b61c03c7d3eb830927a5347ec90578d`

### Source findings
- The Theme mode picker and quick sheet used local font sizes, corner radii and spacing instead of the shared NovaSurf design tokens.
- The Userscripts manager/editor used a mix of local font sizes, spacing and per-row backgrounds rather than the shared Settings row treatment.

### Changes
- [x] Aligned the three-way System / Light / Dark picker with shared typography, spacing, corner-radius and accent-gradient tokens.
- [x] Aligned the quick Appearance sheet title, spacing and padding with shared tokens.
- [x] Applied shared row surfaces to both Userscripts sections; standardized list and editor typography/spacing while preserving monospaced script code.
- [x] Kept ThemeManager behavior, stored preference key, userscript store operations, import flow and script runtime behavior unchanged.

### Verification
- [x] Reviewed the two target files and exact token declarations in AppTheme.swift / Components.swift.
- [x] Confirmed this batch changes presentation only; no settings keys or userscript engine files changed.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Light/Dark, System appearance, Dynamic Type, Theme picker selection, Userscripts empty/list/editor states: pending.

### Boundary
Source-level consistency work only. No claim of successful iOS build or device visual verification.


## 2026-12-25 — Theme consistency batch 2: Downloads presentation

Branch: `fix/tab-switcher-stable-layout`

### Changes
- [x] Replaced remaining standard Downloads text styles with shared Theme typography tokens.
- [x] Aligned common row/action spacing and tile/action-bar corner radii with Theme spacing and radius tokens.
- [x] Preserved deliberately sized SF Symbols, download state colors, progress behavior, selection actions, and all DownloadManager calls.

### Verification
- [x] Source diff limited to `DownloadsListView.swift`; this is presentation-only.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Downloads screen Light/Dark, selection bar, add-link row, progress/status rows, Dynamic Type and accessibility checks: pending.

### Boundary
No download-engine behavior was changed. Build and device visual verification remain pending.


## 2026-12-25 — Owner sequencing decision: defer combined build

- Owner requested that additional coherent UI/theme and essential feature batches be completed before beginning the next test cycle.
- Accumulate approximately 3–4 completed batches, then prepare the combined build and run the planned device matrix together.
- No GitHub Actions build was triggered for the Tab Switcher or theme/UI commits in this checkpoint.


## 2026-12-25 — Settings: Customised Sites overview

Branch: `fix/tab-switcher-stable-layout`

### Source findings
- Per-site display/protection values are persisted in `SiteSettingsStore.sites`.
- Ad-block exemptions are stored separately under `AdBlocker.exemptKey`.
- The Settings hub had no single place to review the combined per-site configuration; users had to inspect Menu > Site per page or the Ad Blocking allowed-sites section.

### Changes
- [x] Added a Customised Sites entry to the Settings hub.
- [x] Added a combined, sorted overview of domains with either SiteSettings overrides or an ad-block exemption.
- [x] Show explicit active overrides: Desktop/Mobile, zoom, JavaScript off, pop-up guard on/off, and ad-block exemption.
- [x] Added a per-domain reset that clears both SiteSettings and the ad-block exemption.
- [x] Kept the existing Menu > Site sheet as the editor; no new persistence key or schema was introduced.
- [x] Kept an allowed subdomain's reset scoped to that exact exemption; it does not clear the parent registrable-domain SiteSettings record unless the row itself represents that stored key.

### Verification
- [x] Reviewed the existing SiteSettingsStore and AdBlocker storage APIs before implementation.
- [x] Source-level inspection confirms the overview reads the two existing stores and reset writes through their existing APIs.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone: empty state, mixed overrides, allowed-only domains, reset, persistence after relaunch, Light/Dark and Dynamic Type: pending.

### Boundary
Source implementation only. No build or device verification is claimed.


## 2026-12-25 — Browser Menu presentation consistency

Branch: `fix/tab-switcher-stable-layout`

### Source findings
- The Browser Menu already used shared semantic colors and card surfaces, but retained local spacing and fixed font sizes for tile labels and badges.
- Script-command rows and outer sheet insets also used local values rather than the shared Theme spacing scale.

### Changes
- [x] Standardized tile-label and badge typography on `Theme.Typo`.
- [x] Standardized four-column grid spacing, outer sheet insets, library/script row spacing and padding on `Theme.Space`.
- [x] Preserved fixed SF Symbol sizes, tile icon height, New Tab's 44 pt control, all actions and menu ordering.
- [x] No navigation, browser state, download or userscript runtime behavior changed.

### Verification
- [x] Source diff reviewed; only `BrowserMenuSheet.swift` changed in this batch.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Light/Dark, Dynamic Type, menu scrolling, tile hit areas and Script commands: pending.

### Boundary
Presentation-only source change. No build or device verification is claimed.


## 2026-12-25 — Address Bar presentation consistency

Branch: `fix/tab-switcher-stable-layout`

### Changes
- [x] Replaced fixed address-field text and Cancel action font sizes with shared Dynamic Type typography.
- [x] Replaced media-count badge font size with the shared micro typography token.
- [x] Aligned common field, suggestion-card and horizontal insets with shared Theme spacing.
- [x] Preserved intentionally fixed SF Symbol glyph sizes, field height, gesture handling, focus logic, suggestion behavior and navigation.

### Verification
- [x] Source diff reviewed; only `AddressBar.swift` changed in this batch.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone keyboard/focus, select-all, suggestions, reload, media sheet, swipe gestures, Light/Dark and Dynamic Type: pending.

### Boundary
Presentation-only source change. No build or device verification is claimed.


## 2026-12-25 — Settings Hub spacing consistency

Branch: `fix/tab-switcher-stable-layout`

### Changes
- [x] Standardized spacing in the Settings brand card and SettingsHubRow on shared Theme spacing tokens.
- [x] Preserved the section order, labels, NavigationLink destinations, icon sizes and brand colors.

### Verification
- [x] Source diff reviewed; only `SettingsView.swift` changed in this batch.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Light/Dark, Dynamic Type, scrolling and Settings navigation checks: pending.

### Boundary
Layout-only source change. No build or device verification is claimed.


## 2026-12-25 — Library presentation consistency

Branch: `fix/tab-switcher-stable-layout`

### Changes
- [x] Standardized Library search-field and list-row spacing on shared Theme spacing tokens.
- [x] Preserved search matching, bookmark/history ordering, context menus, deletion, selection and navigation.
- [x] Kept deliberately sized search/reload glyphs and the 44 pt search field height unchanged.

### Verification
- [x] Source diff reviewed; only `LibraryView.swift` changed in this batch.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Light/Dark, keyboard/focus, search results, context menus, swipe-to-delete and Dynamic Type: pending.

### Boundary
Presentation-only source change. No build or device verification is claimed.


## 2026-12-25 — Download branch integration audit

### Finding
- Compared `fix/tab-switcher-stable-layout` with `fix/webkit-download-resume`; the branches have diverged and are not a safe direct merge.
- The download-resume branch adds background URLSession task suspension state (`pendingSuspensions`), preserves active tasks during Pause/Resume instead of relying on cancellation resume data, and includes range-validator fields/handling.
- `DownloadModels.swift` and `DownloadManager.swift` therefore need a deliberate API/behavior port; `WebDownloadHandler.swift` also removes stale WebKit temp output at startup.

### Decision
- [x] Kept both workstreams separate; no wholesale merge or unreviewed file replacement.
- [x] Ported DownloadModels.swift, DownloadManager.swift, and WebDownloadHandler.swift after checking public API compatibility; no branch-wide merge.
- [ ] Build and device-test only after the owner begins the grouped test cycle.

### Boundary
This was a source/branch audit only. No download behavior was changed and no build was run.


## 2026-12-25 — Download reliability source port

Target branch: fix/tab-switcher-stable-layout
Source branch: fix/webkit-download-resume

### Ported source
- [x] DownloadModels.swift: added optional rangeValidator and rangeValidatorHeader fields; old persisted items remain decodable because the fields are optional.
- [x] DownloadManager.swift: ported in-place background URLSession task suspension for Pause/Resume; pending-suspension race guard; task reconciliation across relaunch; part validation; unique task identities; strong ETag / Last-Modified + If-Range; strict Content-Range / validator / 416 / 200 fallback handling; orphan artifact cleanup.
- [x] WebDownloadHandler.swift: removed stale process-local WebKit temp-download root at startup; retained same-process resume data and bounded WebView retention.

### Compatibility review
- [x] Public DownloadManager API signatures match the target branch, including enqueue, pause, resume, remove, progress, web-download callbacks and clipboard functions.
- [x] Existing DownloadsListView / HLS call surface remains unchanged; no new external API required.
- [x] No wholesale branch merge was performed; only the three download source files were ported.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone: normal URLSession Pause/Resume, Airplane Mode, relaunch, Range/206 integrity, server ignores Range, expired links, WebKit one-time/cookie/POST downloads, HLS isolation, temp cleanup: pending.

### Boundary
Source port and API-level review only. No build or device verification is claimed.

## 2026-12-25 — Start Page and Bottom Bar presentation consistency

Branch: `fix/tab-switcher-stable-layout`

### Changes
- [x] Start Page: standardized common section spacing on Theme.Space tokens and search/shortcut text styles on Theme.Typo; preserved search suggestions, navigation, shortcut actions, wallpaper contrast, fixed icon sizes and control geometry.
- [x] Bottom Bar: standardized tab-count typography and pill horizontal inset on shared Theme tokens; preserved all six actions, long-press new-tab behavior, download live strip, fixed glyph sizes and 50 pt control height.
- [x] Audited Bottom Bar surfaces: existing semantic Theme colors and control geometry were already consistent, so no broad visual rewrite was made.

### Verification
- [x] Reviewed source changes against Theme token declarations and current action structure.
- [ ] XcodeGen + iOS Release build: pending.
- [ ] iPhone Light/Dark, Dynamic Type, wallpaper, suggestions, shortcut actions, tab count, long-press, download strip and touch-target checks: pending.

### Boundary
Presentation-only source changes. No build, IPA or device verification was run. Continue to defer the grouped test cycle until the owner gives the next command.
