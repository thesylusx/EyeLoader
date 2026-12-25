# EyeLoader - Master Feature Checklist

Updated: 2026-12-25. Tags: `[DONE]` / `[IN CODE - NOT BUILT]` / `[DEVICE TEST PENDING]` / `[PENDING]` / `[DROPPED]`. See `DEVELOPMENT_ROADMAP.md` and `WORK_LOG.md`. Preserve native SwiftUI + WKWebView and the manual unsigned IPA workflow.

## A. Settings
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Settings Hub spacing consistency: brand card and navigation rows use shared Theme spacing tokens; verify Light/Dark and Dynamic Type.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Theme consistency batch 1: shared-token styling for Theme picker/quick sheet and Userscripts list/editor; review Light/Dark and Dynamic Type in the combined build.
- [DONE] Settings hub (General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About), notifications toggle, Toolbox page
- [DONE] Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Customised Sites overview in Settings: merged per-site overrides + ad-block exemptions, details per domain, reset per domain; verify list updates and persistence.

## B. Browser
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Library presentation consistency: shared spacing for search and bookmark/history rows; verify keyboard, search, context menus and Light/Dark.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Start Page presentation consistency: shared Theme spacing and Dynamic Type typography for sections, search field and shortcut labels; verify suggestions, shortcut actions and wallpaper contrast.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Bottom Bar presentation consistency: shared Theme typography for tab count and spacing token for pill inset; verify all six controls, long-press new tab, download strip and touch areas.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Address Bar theme consistency: shared typography and spacing for field, Cancel action, media badge and suggestions; verify keyboard/focus, suggestions and Dynamic Type.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Browser Menu theme consistency: shared typography and spacing tokens for tile labels, badges, grid and script-command rows; verify Light/Dark, Dynamic Type and touch targets.
- [DONE] WKWebView tabs, tab switcher (bottom-up), address bar + suggestions, history, bookmarks, desktop site, dark page, find on page
- [DONE] Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard, banner cleanup
- [DONE] Cleaner start page + toggles, tab restore
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] P0 Tab Switcher fix: remove odd-count spacer that caused parity-based column shifts; explicit close transitions and local active-state animation. Test 3→2, 5→4, 10+ tabs, Grid/List, and both orientations.
- [DONE] Link long-press menu: Open in New Tab, Download Link, Copy Link, Download Image
- [IN CODE - NOT BUILT] Tab gestures: address bar swipe (previous tab / new tab), long-press address = Copy Link / Share / Paste & Go; long-press tab count = new tab
- [IN CODE - NOT BUILT] Page tools: save as PDF / screenshot (visible viewport screenshot only; video/DRM regions may be black)
- [IN CODE - NOT BUILT] Start page search suggestions (local bookmarks/history data only)
- [PENDING] Backup / restore (JSON via Files)
- [DROPPED] Private tab, DNS section

## C. Video detection & HLS
- [DONE] In-page media detection, quality sheet, HLS parser + downloader, multi-stream selector
- [PENDING] HLS video + audio merge (feasibility check first)

## D. Notifications & live progress
- [DONE] Local notifications, live strip, bottom bar ring + badge
- [DROPPED] Live Activity / Dynamic Island

## E. Downloads
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Downloads presentation consistency: shared typography, spacing and radius tokens; verify the add-link row, selection bar and status rows in Light/Dark.
- [DONE] Multi-part background URLSession engine, pause / resume, speed / ETA, page-click downloads, multi-select, notifications and live progress.
- [IN CODE - NOT BUILT] NetworkAutoResume for normal URLSession download rows (connectivity-only failures; max 5 attempts; WebKit/HLS excluded).
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] WebKit page-download resume-data handling ported to `fix/tab-switcher-stable-layout`; same-process only, fallback may restart.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] URLSession Pause/Resume now suspends background tasks in place; resume reattaches to them and recreates missing parts. Range validators, strict Content-Range checks, part-size validation and orphan cleanup added; verify on device.
- [PENDING] Search / filter / rename; verify actual multi-range behavior and background relaunch on device.

## F. Player
- [DONE] Custom AVPlayer player, background audio, Now Playing controls, remembered position, fullscreen, playback speed, transport controls
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Seek bar + drag-to-seek, ±10 s controls and left/right double-tap seeking; external SRT/WebVTT import, display and subtitle delay controls.
- [IN CODE - NOT BUILT / DEVICE TEST PENDING] Portrait-first player entry, in-player Portrait/Landscape toggle, restoration of the orientation shape present on entry, and center-zone downward swipe to dismiss. Brightness/volume adjustment remains in the left/right side zones.
- [PENDING] Long-press 2x playback, Picture in Picture; MKV / WebM via library (last, build-risk check).

## G. Ad blocker
- [DONE] M5 base blocker, Ad blocker v2 (downloadable lists, third-party-only rules, ad-slot hiding, fallback)
- [PENDING] Block taps on `target=_blank` links to unknown ad domains (needs a safe native check; only known redirect networks are stopped now)

## Work order
1. Owner-controlled grouped build/test of the accumulated feature branch; begin only after the owner gives the next command. Start with the critical WKDownload interruption/resume case, then URLSession Pause/Resume and range integrity.
2. In the same approved test cycle, cover Tab Switcher layout/close cases and the accumulated Light/Dark, Dynamic Type, keyboard, accessibility and touch-target checks for the updated screens.
3. After build/device results, fix only confirmed regressions; then continue with the next approved roadmap task: Downloads search/filter/rename or Backup/Restore.
4. HLS audio/video merge remains feasibility-audit-first; codec-library work remains last and requires a separate build-risk review.
