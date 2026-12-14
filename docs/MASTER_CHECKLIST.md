# EyeLoader - Master Feature Checklist

Updated: 2026-12-14. Tags: `[DONE]` / `[PENDING]` / `[DROPPED]`. Owner rules: real practical features only; no widget / extension targets (keeps the unsigned GitHub Actions IPA build safe); no extended clipboard auto-detection.

## A. Settings
- [DONE] Settings hub (General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About), notifications toggle, Toolbox page
- [DONE, not built] Per-site settings (menu > Site): desktop site, page zoom, JavaScript, pop-up guard, ad blocking, reset
- [PENDING] Overview list of all customised sites in Settings

## B. Browser
- [DONE] WKWebView tabs, tab switcher (bottom-up), address bar + suggestions, history, bookmarks, desktop site, dark page, find on page
- [DONE] Userscripts engine v2 (GM_ bridge), pop-up / ad-redirect guard, banner cleanup
- [DONE] Cleaner start page + toggles, tab restore
- [DONE, not built] Link long-press menu (fff0437): Open in New Tab, Download Link, Copy Link, Download Image
- [PENDING] Page tools: save as PDF / screenshot
- [PENDING] Start page search suggestions
- [PENDING] Backup / restore (JSON via Files)
- [DROPPED] Private tab, DNS section

## C. Video detection & HLS
- [DONE] In-page media detection, quality sheet, HLS parser + downloader, multi-stream selector
- [PENDING] HLS video + audio merge (feasibility check first)

## D. Notifications & live progress
- [DONE] Local notifications, live strip, bottom bar ring + badge
- [DROPPED] Live Activity / Dynamic Island

## E. Downloads
- [DONE] Multi-part background engine, pause / resume, speed / ETA, page-click downloads, multi-select, Retry / resumeData status
- [PENDING] Search / filter / rename, auto-resume on network drop

## F. Player
- [DONE] Custom player, background audio, rotate / fullscreen, Now Playing controls, remembered position
- [PENDING] Swipe volume / brightness, long-press 2x, subtitles, Picture in Picture; mkv / webm via library (last, build-risk check)

## G. Ad blocker
- [DONE] M5 base blocker
- [DONE, not built] Ad blocker v2 (d46beac): downloadable lists (EasyList, OISD Small, EasyPrivacy, custom https URLs) as third-party-only rules, ad-slot hiding, weekly update, fallback to basic list, per-site Allowed sites kept
- [PENDING] Block taps on `target=_blank` links to unknown ad domains (needs a safe native check; only known redirect networks are stopped now)

## Work order
Combined build now -> 1. Page tools  2. Start page suggestions  3. Backup, Downloads extras, player extras, HLS merge, mkv / webm
