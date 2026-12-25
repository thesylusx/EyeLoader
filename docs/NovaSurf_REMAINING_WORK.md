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

### 2. Media Player / fullscreen — source work exists; build/device verification pending
- Native WebKit fullscreen changes were made to avoid the previous JS interception path.
- Player source includes portrait-first entry, orientation toggle/restoration, swipe-down dismissal, seeking, speed, and external subtitle support.
- **Remaining:** build and test fullscreen enter/exit on multiple sites, playback continuity, black-screen behavior, status bar/Home Indicator/toolbar overlap, orientation changes, cancelled swipe behavior, subtitles, seek controls, volume/brightness gestures, and PiP feasibility.
- Do not call this complete until real-device tests pass.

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
2. Build and device-test the current Player/UI branch; fix only confirmed defects.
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
- Work order: download reliability → Tab Groups regression → consolidated browser batch build/device test → Userscripts security → Settings PR #7 build/device verification → Downloads search/filter/rename → HLS feasibility.


## PR #6 integration warning — 2026-12-26

Main-only documentation updates made the existing PR #6 branch diverge: live compare is 3 ahead / 0 behind and GitHub reports not mergeable. Its PR diff includes five documentation files in addition to the three intended download source files. Do not merge as-is; preserve the source changes and reconcile against current main first.


## Current download candidate — 2026-12-26

PR #6 (`integration/download-stability`) is the clean current-main candidate: 3 commits ahead / 0 behind, exactly three download source files changed, mergeable=true. It remains Draft and unbuilt/untested. PR #4 was closed without merging because it contained stale docs; PR #2 is also superseded.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

## 2026-12-26 — Settings follow-up
- [IN CODE - NOT BUILT] Customised website settings overview implemented on `feat/custom-site-settings-overview`.
- Remaining: exact-branch XcodeGen/iOS Release build and iPhone checks for empty state, saved overrides, live count and reset behavior.


## 2026-12-26 — Backup & Restore source candidate
- [IN CODE - NOT BUILT] Versioned JSON Backup & Restore UI and service added on `feat/custom-site-settings-overview` / Draft PR #7 to avoid creating another branch.
- Verify iOS Files exporter/importer behavior, corrupt and oversized JSON rejection, data preview, successful restore, read-back rollback, app restart, and userscript warning on the exact branch.
- Do not mark complete until XcodeGen/iOS Release build and owner iPhone checks pass.
