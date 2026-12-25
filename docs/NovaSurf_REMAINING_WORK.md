# NovaSurf — Remaining Work & Completion Plan

**Repository:** `thesylusx/EyeLoader`  
**Active integration branch:** `integration/download-stability`  
**Last branch HEAD checked:** `98a1283195689ffbf17a742e417fd36d3aad6e2f`  
**Status date:** 2026-12-24

> This document is a project checkpoint, not a claim that every listed feature has been built or tested. Source-committed, build-verified, and iPhone-verified are separate states.

## Current status

### 1. Premium UI / branding — partially implemented
- Existing source work includes design tokens/shared components, start-page and address-bar polish, grouped browser menu, Library presentation, Settings hub, download-list presentation, and AdBlock/Toolbox row consistency.
- Player UI source includes glass controls, custom scrubber, gradient play button, audio-only artwork, and external SRT/WebVTT subtitle controls.
- Tab Switcher has Grid/List presentation.
- NovaSurf in-app logo/theme and an SVG brand mark exist.
- [x] Replaced the iOS AppIcon PNG with NovaSurf globe-and-wave artwork (1024×1024; asset catalog filename retained).
- **Remaining:** run a complete visual review of Start Page, Address Bar, Menu, Tabs, Library, Settings, AdBlock and Toolbox in light/dark appearances.
- **Verification:** Xcode/iOS build and full iPhone visual regression are not confirmed by this checkpoint.

### 2. Native Media Player / fullscreen — source implementation complete; verification gate remains
- The candidate uses native AVPlayer only for NovaSurf's custom player. It does not import the stale branch's CSS fullscreen implementation or Aloha player.
- Implemented: per-tab AVPlayer ownership/reuse; release on tab switch/navigation; conditional prewarm while the page continues playing; safe position/audio handoff; readiness/retry handling; background audio and Now Playing; native PiP; SRT/WebVTT file import, overlay and delay; 0.5x–4x speed; double-tap ±10 s; press-and-hold 2x; horizontal swipe-to-seek with live preview; scrubber; orientation/portrait-first entry; swipe-down dismissal; brightness/volume gestures; buffering/failure UI.
- Unsupported containers are no longer advertised as native AVPlayer formats; they remain available through Quick Look.
- **Remaining is verification only:** exact-branch XcodeGen/iOS Release build and owner iPhone regression. No build, Actions run or iPhone test has been performed for this candidate.
- Do not merge or mark released until the exact candidate builds and the iPhone matrix passes. HLS download audio rendition/muxing is a separate task, not a Native Player blocker.

### 3. Download reliability — critical real-device test pending
- A WKDownload resume-data source fix exists on the separate `fix/webkit-download-resume` branch. It resumes through the originating WKWebView where possible and has bounded retained WebViews.
- **Known limitation:** WebKit resume data may be nil; one-time/cookie-bound/POST-only links may not recover through a fresh URLSession fallback. Resume after process death/relaunch is not promised.
- **Remaining:** build the correct download branch and test large page-triggered downloads, Airplane Mode interruption/recovery, Pause/Resume, repeated interruption, removal during resume, backgrounding, relaunch behavior, final file integrity/openability, and temp/duplicate cleanup.
- Keep page-triggered WebKit downloads, URLSession multipart downloads, and HLS downloads as distinct paths when diagnosing failures.

### 4. Advanced Tab Management — implementation/device verification pending
- Grid/List switcher exists.
- **Remaining:** verify group create, move, delete, restore, tab persistence, and app relaunch/session behavior. Preserve current tab behavior.

### 5. Settings / AdBlocker — partially implemented
- AdBlock and Toolbox visual row consistency work exists.
- **Remaining:** verify filter updates, allowlist, custom rules, blocked-request statistics, and whether settings actually affect page behavior; finish documentation and visual checks.

### 6. Userscripts security — design decision pending
- Existing userscript engine exists.
- Per-userscript named `WKContentWorld` isolation has not been approved/implemented according to the work checkpoint.
- **Remaining:** read-only security review, decide architecture, obtain approval, then implement and test isolation and compatibility.

### 7. Final integration / stability — not complete
- **Remaining:** compare branch contents and dependencies, create a safe integration plan, run full regression, update project documentation, review Draft PRs, and complete final personal-install testing.
- Do not merge branches or modify `main` without explicit approval.

## Recommended order

1. Finish the remaining Premium UI/branding item: new AppIcon asset and visual consistency review.
2. Build and device-test the Native Player completion candidate; fix only confirmed device defects.
3. Build and device-test the download-resume branch, prioritizing the reported large `.m4v` Airplane Mode failure.
4. Verify Advanced Tab Management persistence and group operations.
5. Complete AdBlock/Settings behavior and documentation.
6. Perform Userscripts security review and seek approval before architecture changes.
7. Plan final integration and run full regression/stability checks.

## Rules for every batch

- Verify the current branch HEAD before editing.
- Inspect only relevant files; do not rescan the whole repository unnecessarily.
- Preserve existing working behavior, settings keys, public APIs, subtitles, and download paths.
- Make one focused batch and commit all intended source/documentation changes to GitHub.
- Never trigger a build/release unless explicitly authorized by the owner.
- Report exact changed files and commit SHA.
- Report tests actually performed. Distinguish source review, syntax check, Xcode build, and iPhone device test.
- Never claim a feature is complete based only on source code.
- Update `docs/WORK_LOG.md`, `docs/PROJECT_STATUS.md`, `docs/MASTER_CHECKLIST.md`, and `docs/NEXT_TASK.md` when a batch changes project status.

## Immediate next task

Complete source review of Draft PR #6 (`integration/download-stability`) and, only after owner authorization, build and device-test the download reliability candidate. Player/UI polish and HLS muxing are paused behind download and tab-management stability gates. Do not run GitHub Actions or claim an iOS build passed without owner authorization and an actual result.


## 2026-12-25 priority update

The download reliability source from the old `fix/webkit-download-resume` branch is now ported to `integration/download-stability`, which starts from current main. This is not verified yet. The immediate next gate is a full build and owner iPhone test matrix. Tab Groups device regression follows. Player/HLS expansion is intentionally paused until these stability gates are cleared.


## 2026-12-26 continuation update

- PR #6 is 3 ahead / 0 behind main and changes exactly three download source files. No Xcode build or owner device test has been performed.
- PR #3 is still awaiting grouped-tab device regression.
- The cumulative browser feature branch is 164 ahead / 33 behind main and is not safe to merge directly.
- Work order: download reliability → Tab Groups regression → consolidated browser batch build/device test → Userscripts security → customised-sites overview → JSON backup/restore → HLS feasibility.


## PR #6 integration warning — 2026-12-26

Main-only documentation updates made the existing PR #6 branch diverge: live compare is 3 ahead / 0 behind and GitHub reports not mergeable. Its PR diff includes five documentation files in addition to the three intended download source files. Do not merge as-is; preserve the source changes and reconcile against current main first.


## Current download candidate — 2026-12-26

PR #6 (`integration/download-stability`) is the clean current-main candidate: 3 commits ahead / 0 behind, exactly three download source files changed, mergeable=true. It remains Draft and unbuilt/untested. PR #4 was closed without merging because it contained stale docs; PR #2 is also superseded.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.