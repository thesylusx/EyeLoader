# EyeLoader - Project Status

Updated: 2026-12-25. App: NovaSurf. Baseline: `main` at `8360e0d`. Master plan: `DEVELOPMENT_ROADMAP.md`; batch history: `WORK_LOG.md`; detailed history: `CHANGELOG.md`; file map: `PROJECT_MAP.md`.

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
- Premium Player/UI branch (commit `bc0fb0f`): portrait-first player entry; in-player Portrait/Landscape toggle; restore the orientation shape present on player entry; center-zone swipe-down dismissal; left/right side-zone brightness/volume. Existing seek/drag-seek, ±10 s/double-tap seeking, speed and external SRT/WebVTT subtitle controls remain in source. Only `Player/MediaPlayerView.swift` changed in this commit. Xcode build and iPhone device testing are pending.

## Tab Switcher P0 fix — source committed, build/device verification pending
- Branch: `fix/tab-switcher-stable-layout` (based on `feat/ui-ux-premium` at `d32d2984`).
- Removed the odd-tab-count spacer responsible for parity-based left/right column shifts.
- Replaced broad whole-grid implicit animation with explicit close transitions and local active-selection animation.
- Preserved bottom alignment, two-column Grid, List view, and BrowserManager tab ordering/selection.
- Build and device tests are not yet verified. Required: 3→2, 5→4, 10+ tabs, close first/middle/last, Grid/List, portrait/landscape, active/non-active close.

## Dropped on purpose
Private tab, DNS section, Live Activity / widget extension, extended clipboard auto-detection (out of scope or risk the unsigned build).

## Backlog (source implementation vs verification)
- Customised Sites overview, Page Tools and Start Page search suggestions are implemented in source; their current branch changes still need the grouped Xcode build and device regression.
- Remaining feature candidates, subject to the owner's next command: Backup / Restore (bookmarks, history, userscripts and settings as JSON via Files); Downloads search / filter / rename; Player long-press 2x and Picture in Picture; HLS audio/video merge (feasibility audit first); MKV / WebM library (last, separate build-risk review).
- Network auto-resume, Player orientation/swipe/subtitles/seeking and the current UI batches are source-implemented but not yet verified in the accumulated feature-branch build/device cycle.

## Known limits (short)
- Page-click downloads (WebKit) cannot pause and die when the app is killed.
- HLS downloads are foreground-only; output .ts (or .mp4 for fMP4); separate audio saved as a second file; DASH / blob / DRM not supported.
- Userscripts: no `GM_setClipboard` / `GM_notification` (warn only), no `@resource`.
- Player opens only AVFoundation formats; others fall back to Quick Look. External SRT/WebVTT files are supported; automatic website subtitle-track extraction is not recorded as implemented.
- Player orientation and swipe-down behavior are source-committed but not Xcode-build/device-verified. Center-drag cancellation and restoring orientation after physical device rotation need real-device checks. System volume adjustment uses an MPVolumeView slider lookup and may be sensitive to UIKit view hierarchy changes.
- Ad blocker: tapped `target=_blank` links to unknown ad domains still open; first compile of a big list can take a minute (cached afterwards).
- Long-press image menu: main frame only; no-extension image saved as .jpg.
- Page tools rows are "web" rows: a failed/removed one cannot be retried from the list (just save again from the menu).
- Auto-resume works only while the app process is alive (foreground or short background time); the background URLSession itself keeps waiting for the network on its own.

## Current owner-confirmed device result
- Installed build: NovaSurf `0.3.3 (36)`.
- FAIL: page-triggered 900.36 MB `.m4v` from Bunkr interrupted by Airplane Mode. WebKit reported `The network connection was lost`; Retry restarted from the beginning.
- This is the critical Phase 1 defect. The source fix is pushed to `fix/webkit-download-resume`; CI build and device verification are pending.

## Current implementation batches
- Premium Player/UI: `feat/ui-ux-premium` at `bc0fb0f` (source committed; Xcode build and iPhone tests pending). See the Player entry above and the chronological record in `WORK_LOG.md`.
- Download reliability: `fix/webkit-download-resume` (separate branch; do not conflate its build/device status with the Player branch).
- WKDownload resume/pause integration: capture WebKit resume data, resume on the originating WKWebView, bounded retained WebViews, cleanup, and explicit fallback. See `WORK_LOG.md`.
- Swift frontend syntax parsing passed for all Swift source files. This does not replace Xcode build or iPhone tests.

## Exact next step
Pause implementation here and wait for the owner's next command. Do not trigger the manual unsigned IPA workflow or start device testing before that instruction. When authorized, run one grouped build/test cycle against the accumulated branch and begin with the critical WKDownload interruption/resume and URLSession Pause/Resume cases, followed by the Tab Switcher and UI regression matrix. Full plan: `DEVELOPMENT_ROADMAP.md`.


## 2026-12-24 branding checkpoint
- NovaSurf AppIcon PNG is now installed at `EyeLoader/Assets.xcassets/AppIcon.appiconset/icon-1024.png` (1024×1024; Contents.json already references it).
- Shared brand palette now exposes semantic blue, cyan, violet and gold tokens; Settings hub and Start Page shortcut accents use these tokens.
- This is a source/documentation checkpoint only. Xcode build and iPhone visual verification are still pending. The full UI theme audit remains open; do not mark the UI/UX phase device-complete.
- See `docs/WORK_LOG.md` and `docs/NovaSurf_REMAINING_WORK.md`.


## 2026-12-25 — Theme consistency batch 1 (source committed; build/device check pending)
- Standardized the System / Light / Dark picker and quick theme sheet on shared NovaSurf typography, spacing, radius and gradient tokens.
- Standardized Userscripts list rows, empty-state typography, and editor field/surface spacing on the same shared tokens; kept the code editor monospaced.
- No settings keys, userscript parsing, import, save, enable/disable, or runtime behavior was intentionally changed.
- This is a targeted consistency pass, not completion of the full screen-by-screen UI audit. Build and Light/Dark device review remain pending.


## 2026-12-25 — Downloads UI consistency checkpoint
- Standardized Downloads screen text styles, common spacing and card/tile radii on shared NovaSurf Theme tokens.
- Deliberately sized SF Symbol glyphs and all download state/action behavior were preserved.
- Presentation-only source change; Xcode build and iPhone visual review remain pending.


## Build/test sequencing — owner decision (2026-12-25)
- Do not start the next Tab Switcher or theme visual test yet.
- Continue accumulating approximately 3–4 coherent completed batches, then prepare the combined IPA/build and run the grouped device regression.
- Current Tab Switcher and theme/Downloads presentation changes remain source-committed only; no new build or device pass is claimed.


## 2026-12-25 — Customised Sites overview (source committed; build/device check pending)
- Added a Settings hub entry for Customised Sites.
- The overview combines domains with saved SiteSettings overrides and domains exempted from ad blocking.
- Each row shows the active overrides and offers a per-domain reset that clears both SiteSettings and the ad-blocking exemption.
- Individual settings remain editable from the existing browser Menu > Site sheet; no new storage format or settings key was introduced.
- Xcode build and iPhone verification remain pending.


## 2026-12-25 — Browser Menu theme consistency (source committed; build/device check pending)
- Standardized the Browser Menu grid spacing, sheet insets, script-command row spacing, badge typography, and tile-label typography on shared Theme tokens.
- Kept icon glyph sizes, 44 pt New Tab control, 48 pt tile touch area, action order, sheet behavior, and all browser actions unchanged.
- This is presentation-only; Xcode build and Light/Dark, Dynamic Type, and touch-target checks remain pending.


## 2026-12-25 — Address Bar theme consistency (source committed; build/device check pending)
- Standardized address-field typography, Cancel action typography, media-count badge typography, and common field/suggestion spacing on shared Theme tokens.
- Kept deliberately sized media/reload/lock glyphs and all address editing, suggestions, gestures, reload and navigation behavior unchanged.
- Xcode build and iPhone keyboard/focus, suggestion, Light/Dark and Dynamic Type checks remain pending.


## 2026-12-25 — Settings Hub spacing consistency (source committed; build/device check pending)
- Aligned Settings brand card and SettingsHubRow spacing/padding on shared Theme tokens.
- Settings navigation, section order, labels and destinations are unchanged.
- Build and Light/Dark, Dynamic Type and accessibility review remain pending.


## 2026-12-25 — Library presentation consistency (source committed; build/device check pending)
- Aligned Library search-field, list-row and common horizontal spacing on shared Theme tokens.
- Bookmark/history/download data, search matching, context menus, delete actions and navigation are unchanged.
- Build and Light/Dark, Dynamic Type, keyboard and list-interaction checks remain pending.


## Branch integration warning — 2026-12-25
- `fix/tab-switcher-stable-layout` and `fix/webkit-download-resume` are diverged branches, not a simple fast-forward pair.
- The download-resume branch changes `DownloadManager.swift` substantially, including background URLSession task suspension and range-validator handling; it also adds fields to `DownloadModels.swift` and stale WebKit temp cleanup.
- No branch-wide merge was performed. The three download source files were ported after API compatibility review; the remaining branch divergence is documentation/history and should not be merged wholesale. Build and device-test only when the owner starts the grouped test cycle.
- Nine UI/Settings source batches are currently accumulated on `fix/tab-switcher-stable-layout`, in addition to the Tab Switcher P0 fix and three-file download reliability port; no new IPA/build or device verification is claimed.


## 2026-12-25 — Download engine reliability port (source committed; build/device check pending)
- Ported the three download-engine files from fix/webkit-download-resume after confirming the public DownloadManager API remained compatible with the current UI branch.
- Normal URLSession Pause now suspends existing background tasks instead of cancelling them for resume data; Resume reattaches to suspended tasks and safely recreates missing unfinished parts.
- Added range validators (strong ETag / Last-Modified with If-Range), strict Content-Range and validator checks, part-file size validation, unique task identities, and orphan artifact cleanup.
- Kept WKDownload resume-data behavior and same-process originating-WebView retention. No branch-wide merge was performed.
- Xcode build and iPhone interruption/relaunch tests remain pending.

## 2026-12-25 — Start Page and Bottom Bar consistency (source committed; build/device check pending)
- Start Page: moved common section spacing and search/shortcut text styles to shared Theme tokens; retained suggestion logic, shortcut behavior, wallpaper contrast handling and fixed icon/control dimensions.
- Bottom Bar: moved tab-count typography and pill horizontal inset to shared Theme tokens; retained six navigation actions, long-press new-tab behavior, download live strip, glyph sizes and 50 pt button hit areas.
- Bottom Bar review found its existing semantic surface colors and fixed control geometry already consistent; no broader redesign was made.
- Build and Light/Dark, Dynamic Type, touch-target and interaction verification remain pending.
