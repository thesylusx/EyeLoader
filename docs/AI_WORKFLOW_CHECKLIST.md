# NovaSurf — AI Ownership & Development Checklist
Updated: 2026-12-21
Repository: `thesylusx/EyeLoader` (app name: NovaSurf)

This is the operating note for continuing work. Treat GitHub branch contents and the latest commit as the source of truth. Do not repeat completed audits or ask both AIs to inspect the whole repository.

## 1. AI ownership — do not mix responsibilities

- **Claude — Player + UI/UX source implementation only.** Continue Player/UI work in `feat/ui-ux-premium`. Do not assign Userscripts or documentation-maintenance work to Claude unless the owner explicitly changes the split.
- **Kilo — documentation maintenance + Userscripts security review.** After a source commit is independently verified, Kilo may update only relevant project docs (no Swift source, builds, Actions, PRs, merges or releases). Userscripts architecture/security remains a separate read-only review unless the owner explicitly approves implementation. Do not ask Kilo to audit Player/UI.
- **Project coordinator (ChatGPT) — workflow, GitHub source cross-check, task sequencing, documentation consistency review, and report review.** Do not claim a build/device test happened unless the owner reports it or CI proves it.

## 2. Current verified position (2026-12-21)

### Premium Player/UI branch
- Branch: `feat/ui-ux-premium`
- Latest branch HEAD: `bb169c0a6dabab5ec147c42ba85a57127f7da38a` (documentation-only commit, checked 2026-12-21). Latest Player source commit: `bc0fb0f076daeedd97db01edf7e70a5b3977bcd2`, parent `22c4e42da34d4c30b1103e1bb78f035265bfb236`. Recheck the live HEAD before every new task.
- Player work already in this branch:
  - Batch 3: `PlayerSubtitles.swift` — SRT/WebVTT parser, timeline, controller, overlay.
  - Batch 4B: subtitle controls/integration in `MediaPlayerView.swift`.
  - Batch 5: premium player controls, custom scrubber, play button and audio artwork in `MediaPlayerView.swift`.
  - Batch 6: visual consistency in AdBlock and Toolbox settings.
  - Batch 7 (`bc0fb0f`): portrait-first entry, in-player orientation toggle, restore entry orientation, center-zone swipe-down dismissal; side zones retain brightness/volume.
  - Existing seek/drag-seek, ±10 s/double-tap, speed and external SRT/WebVTT subtitles remain present in source.
  - `docs/PROJECT_MAP.md` and `docs/WORK_LOG.md` record the current Player files and batches.
- **Not verified yet:** Xcode/iOS build for the latest branch and real iPhone testing of the Player/UI behavior. Source review or Swift syntax parsing is not a substitute.
- The latest Player source batch (Batch 7) is complete in source. The next action is owner-triggered build and iPhone regression testing, not another implementation batch unless testing finds a confirmed defect.

### Other active workstreams
- Download Reliability PR #2 (`fix/webkit-download-resume`): source work exists; full build and iPhone interruption/resume tests remain.
- Advanced Tab Management PR #3 (`feat/advanced-tab-management`): build was reported successful; grouped-tab/session restore device tests remain.
- Userscripts security: Kilo's design review exists; per-userscript named `WKContentWorld` architecture has NOT been approved for implementation.

### Project documentation state
- Existing: `docs/WORK_LOG.md`, `docs/PROJECT_MAP.md`, `docs/MASTER_CHECKLIST.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/PROJECT_STATUS.md`, `docs/PROJECT_NOTES.md`.
- `docs/NEXT_TASK.md`, `docs/DEVELOPMENT_PROGRESS.md`, and `docs/PROJECT_DECISIONS.md` were not found on `feat/ui-ux-premium` when checked. Do not assume they exist.
- Kilo's read-only inspection of local `main` did not reflect the active Player branch: the feature branch contains `EyeLoader/Player/` and both `WORK_LOG.md` and `DEVELOPMENT_ROADMAP.md`.

## 3. Today's coordination work — 2026-12-21

- Corrected the workflow: no redundant full-repository audit by Claude and Kilo.
- Reconfirmed the role split: Claude = Player/UI; Kilo = Userscripts.
- Checked Kilo's recent audit context: it inspected local `main`, not `feat/ui-ux-premium`; therefore its missing-Player-file observations do not describe the active premium branch and must not trigger duplicate work.
- An earlier GitHub check found `feat/ui-ux-premium` 11 commits ahead of `main`, 0 behind; subsequent source/documentation commits were added. This historical count is not current—recheck before planning integration.
- Confirmed the Player subtitle and premium UI batches are already recorded in the branch work log; build/device verification remains outstanding.
- Verified Player Batch 7 commit `bc0fb0f` and synchronized all relevant documentation on `feat/ui-ux-premium`; no build, Actions run, PR, merge or release was triggered.
- Created `docs/AI_WORKFLOW_CHECKLIST.md` and indexed it in `docs/PROJECT_MAP.md` on `feat/ui-ux-premium` (documentation-only commits). No source-code implementation, IPA build, Actions run, PR merge, or release was performed as part of this coordination check.

## 4. Ordered next-step checklist

### Step 1 — Validate the committed Player/UI batch
- [ ] Do not repeat completed implementation or broad audits. The latest source batch is `bc0fb0f`.
- [ ] Owner manually triggers the unsigned IPA workflow only when ready; AI must not trigger it.
- [ ] Install using the owner's normal signing workflow and run the Player regression listed in `MASTER_CHECKLIST.md` / `WORK_LOG.md`.
- [ ] Fix only confirmed defects in a small, separately approved Claude batch. Long-press 2x and PiP are future tasks, not part of the current verification batch.

### Step 2 — Download Reliability validation
- [ ] Build and test PR #2 on iPhone: large page-triggered download, Airplane Mode interruption, Retry/Resume, repeated interruption, Pause/Resume, Remove, background/relaunch behavior, final file size/openability, duplicate/temp cleanup.
- [ ] Do not claim process-death resume if the current design only supports same-process WebKit resume.

### Step 4 — Advanced Tab Management validation
- [ ] Test group create, rename, move, delete, restore, app relaunch and session restoration on device.
- [ ] Keep PR #3 separate; do not merge without owner approval.

### Step 5 — Userscripts (Kilo)
- [ ] Resume only the Userscripts security workstream.
- [ ] Before implementation, present the proposed architecture and risks for owner approval.
- [ ] No per-userscript named `WKContentWorld` implementation until explicitly approved.
- [ ] Preserve GM API compatibility and test frame matching, redirects, SPA navigation and page compatibility.

### Step 6 — Integration and release readiness
- [ ] Validate each branch independently before planning integration.
- [ ] Run full regression: navigation, tabs, all download paths, HLS, Player, Userscripts, AdBlock, settings, persistence and notifications.
- [ ] Prepare a merge/integration plan; never merge or release without explicit owner approval.

## 5. Strict token and scope rules for Claude and Kilo

1. **Token budget is a hard constraint.** Spend tokens on the assigned task, not broad explanations or repeated discovery.
2. Do not perform a full repository audit, project summary, or roadmap rewrite.
3. Read project notes first; then open only the minimum source files directly needed for the current task.
4. Do not reread files already examined in the same session unless a specific uncertainty requires it.
5. Do not dump entire source files or large diffs into chat. Use targeted sections and concise evidence.
6. One prompt = one task. No bonus features, refactors, cleanup, or speculative improvements.
7. Before editing, state: exact branch, starting HEAD SHA, task, and files to change. Stop if branch/HEAD is unexpected.
8. Keep changes small. Preserve existing APIs, settings keys, storage formats, and working behavior.
9. No destructive Git operations, force-push, branch deletion, PR merge, release, or GitHub Actions build unless the owner explicitly instructs it.
10. At about 70–80% of available usage, stop implementation and save a concise checkpoint. Do not start another task.
11. End every batch with: changed files, behavior changed, commit SHA, tests actually run, build status, device tests still needed, and one exact next task.
12. Clearly label claims: SOURCE-VERIFIED / BUILD-VERIFIED / DEVICE-VERIFIED / NOT TESTED.

## 6. Compact Claude resume prompt

Use this only in Claude's existing NovaSurf Player/UI conversation or a new conversation if the old context is unavailable:

"Continue the existing NovaSurf Player/UI task. You are responsible ONLY for Player and UI/UX in branch `feat/ui-ux-premium`; do not work on Userscripts. Token usage is a strict limit: do not perform a repository-wide audit, do not rewrite the roadmap, do not read unrelated files, do not repeat completed work, and do not dump whole files. First use your existing conversation context to identify the exact last Player/UI task you were working on and where it stopped. Cross-check only the minimum relevant entries in `docs/WORK_LOG.md`, `docs/MASTER_CHECKLIST.md`, and `docs/PROJECT_STATUS.md`. Then verify the remote branch and starting HEAD SHA. If the interruption point is clear, report it in at most 8 bullets and propose the smallest next action. If it is unclear, do not guess: inspect only the relevant Player checklist items and minimum source files to identify one next task. Do not edit until I approve the exact task and files. No build/Actions, PR, merge, release, or destructive Git operation. If usage reaches roughly 70–80%, stop and save a concise checkpoint. Finish with the exact next task."

## 7. Compact Kilo rule

Kilo owns documentation maintenance after ChatGPT verifies the source commit and exact changed-file list. It must first inspect the current feature branch and relevant docs, then update only docs that genuinely need synchronization; preserve history and existing wording, never edit Swift source, and label source/build/device status accurately. Do not create missing docs unless explicitly requested. Kilo's Userscripts role remains a separate read-only architecture/security review; implementation requires explicit owner approval. Never ask Kilo to audit Player/UI or the entire repository.

---
This checklist is a coordination record, not proof that builds or device tests passed. Update it after each meaningful batch and keep the latest status explicit.


## 2026-12-26 operating update

- Claude has exhausted its available usage and has no active assignment. Do not create new Claude tasks until the owner says it is available again.
- Kilo's Userscripts work remains a read-only architecture review; named `WKContentWorld` isolation has not been approved for implementation.
- ChatGPT is currently coordinating repository inspection, focused source review, implementation sequencing and main-branch documentation updates.
- Use `integration/download-stability` for the active download/stability batch. Do not add Player/HLS work while the critical download and Tab Groups verification gates remain open.
- Current GitHub state: PR #6 is 3 ahead / 0 behind main with three download source files; PR #3 has a successful previous build/install but device regression pending; `feat/browser-gestures` is 164 ahead / 33 behind main and must not be merged directly.
- Never trigger the manual IPA workflow without explicit owner authorization.


## 2026-12-26 — Active branch correction

The active integration branch is now `integration/download-stability`, with Draft PR #6 (3 ahead / 0 behind main; exactly three source files; mergeable=true). PR #4 and PR #2 are closed as superseded, not merged. No build/device verification has occurred. Continue to defer Player/HLS implementation until the download and tab-management gates clear.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.