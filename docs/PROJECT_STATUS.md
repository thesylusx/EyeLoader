# EyeLoader - Project Status

**Current milestone:** M3 Download Engine - code committed, awaiting test build (tag v0.3.0)

## Completed
- M1 Foundation (v0.1.0 built, installed, verified on device)
- M2 Browser Core + reference-design restyle (v0.2.1 built successfully per owner)
- M3 code: background multi-part download engine, startup/recovery reconcile, Downloads library tab + start-page Downloads button, clipboard link detection, Settings > Downloads

## Pending
- Verify M3 on device (tag v0.3.0), fix build/UI issues
- Owner-requested, NOT yet implemented (never reached `main`):
  - Build workflow triggered only by `workflow_dispatch` with optional `version` input (blank = auto tag like v0.x.y-r<run_number>), auto-create tag + GitHub Release with the unsigned IPA
  - Cleaner start page (no center logo block, closer to the clean white reference, dual-theme stays expandable)
  - Lightweight WKUserScript / Tampermonkey-style userscript option (enable/disable, add/toggle scripts)
- M4 Media/Player (in-playback detection + bottom sheet, direct MP4 stays .mp4, AVPlayer, background audio, orientation button)
- M5 Ad blocker + DNS section

## Active issues / blockers
- Not compiled locally; first CI run may reveal compile errors in the new `EyeLoader/Downloads/` files.
- The previous session's M3 work (stopped at "checking startup and recovery code") was never committed; M3 was rebuilt from scratch in this session and the startup/recovery logic was reviewed as part of it.

## Exact next step
Add/confirm release tag v0.3.0 (CHANGELOG section already exists) -> check Actions -> install -> test: tap a zip/apk link in a page (should land in Downloads), paste a direct .mp4 link in Library > Downloads, pause/resume, kill the app mid-download and reopen (should continue), copy a .mp4 link and reopen the app (clipboard prompt), check Files > EyeLoader > Downloads. Report errors or odd behaviour.
