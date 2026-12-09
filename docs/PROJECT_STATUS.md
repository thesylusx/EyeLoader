# EyeLoader - Project Status

**Current milestone:** M3 Download Engine - v0.3.0 tested on device, v0.3.1 fixes committed, awaiting test build

## Completed
- M1 Foundation (v0.1.0)
- M2 Browser Core + reference-design restyle (v0.2.1)
- M3 Download Engine (v0.3.0, owner-tested): clipboard link detection OK, pasted direct link downloads and plays, pause/resume OK, background download OK (app stayed open in recents)
- v0.3.1 fixes (code committed, not yet tested): page-click downloads (APK etc.) via WebKit downloads; popup-tab parent tracking, back-to-parent, left-edge swipe

## Pending
- Test v0.3.1 on device: APK download on Rexdl / LiteAPK; ad popup -> Back button and left-edge swipe return to the opener; direct .mp4 / .zip links (owner had no test links yet)
- Owner-requested, NOT yet implemented:
  - Build workflow triggered only by `workflow_dispatch` with optional `version` input (blank = auto tag like v0.x.y-r<run_number>), auto-create tag + GitHub Release with the unsigned IPA
  - Cleaner start page (no center logo block, closer to the clean white reference, dual-theme stays expandable)
  - Lightweight WKUserScript / Tampermonkey-style userscript option (enable/disable, add/toggle scripts)
- M4 Media/Player (in-playback detection + bottom sheet, direct MP4 stays .mp4, AVPlayer, background audio, orientation button). Owner note: current video playback (Quick Look preview) feels like a popup; the proper custom player comes in M4.
- M5 Ad blocker + DNS section

## Active issues / blockers
- Not compiled locally; first CI run of v0.3.1 may reveal compile errors (new: `WebDownloadHandler.swift`, changed: BrowserTab / BrowserManager / BrowserContentView / DownloadManager).
- Exact error text from the APK sites was not captured. Fix targets the likely cause (one-time / expiring links re-requested by our own URLSession). If APK still fails, get the exact message or a screenshot.
- Page-click downloads are handled by WebKit (not multi-part, cannot pause, die when the app is killed -> shown as failed with Retry).

## Exact next step
Tag v0.3.1 (CHANGELOG section exists) -> install -> test: (1) APK from Rexdl and LiteAPK, (2) tap an ad/popup link, then Back / left-edge swipe returns to the previous tab, (3) normal Back inside a normal tab still works. Report results or exact error text.
