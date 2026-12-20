# NovaSurf — AI Ownership & Development Checklist
Updated: 2026-12-21
Repository: `thesylusx/EyeLoader` (app name: NovaSurf)

This is the operating note for continuing work. Treat GitHub branch contents and the latest commit as the source of truth. Do not repeat completed audits or ask both AIs to inspect the whole repository.

## 1. AI ownership — do not mix responsibilities

- **Claude — Player + UI/UX implementation.** Continue the existing Player/UI work in the designated branch. Do not assign Userscripts security work to Claude unless the owner explicitly changes the assignment.
- **Kilo — Userscripts / UserScript Security.** Its role is limited to Userscripts architecture, security review, and a separately approved implementation task. Do not ask Kilo to audit Player/UI.
- **Project coordinator (ChatGPT) — workflow, source cross-check, task sequencing, and review of the reports.** Do not claim a build/device test happened unless the owner reports it or CI proves it.

## 2. Current verified position (2026-12-21)

### Premium Player/UI branch
- Branch: `feat/ui-ux-premium`
- Last known HEAD before this checklist note: `2d7eff338fe5ff34df7e0bf1f1e752c0f7591206`
- Branch comparison before adding this coordination note: 11 commits ahead of `main`, 0 behind (checked 2026-12-21). Documentation-only commits have since been added on this branch. Always verify the live HEAD and ahead/behind count before starting another task; do not rely on this historical count.
- Player work already in this branch:
  - Batch 3: `PlayerSubtitles.swift` — SRT/WebVTT parser, timeline, controller, overlay.
  - Batch 4B: subtitle controls/integration in `MediaPlayerView.swift`.
  - Batch 5: premium player controls, custom scrubber, play button and audio artwork in `MediaPlayerView.swift`.
  - Batch 6: visual consistency in AdBlock and Toolbox settings.
  - `docs/PROJECT_MAP.md` and `docs/WORK_LOG.md` record the above.
- **Not verified yet:** Xcode/iOS build for the latest branch and real iPhone testing of the Player/UI behavior. Source review or Swift syntax parsing is not a substitute.
- The exact last interrupted Claude action is not established by this note. Claude must use its existing conversation context first; do not invent what was interrupted.

### Other active workstreams
- Download Reliability PR #2 (`fix/webkit-download-resume`): source work exists; full build and iPhone interruption/resume tests remain.
- Advanced Tab Management PR #3 (`feat/advanced-tab-management`): build was reported successful; grouped-tab/session restore device tests remain.
- Userscripts security: Kilo's design review exists; per-userscript named `WKContentWorld` architecture has NOT been approved for implementation.

### Project documentation state
- Existing: `docs/WORK_LOG.md`, `docs/PROJECT_MAP.md`, `docs/MASTER_CHECKLIST.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/PROJECT_STATUS.md`, `docs/PROJECT_NOTES.md`.
- `docs/NEXT_TASK.md`, `docs/DEVELOPMENT_PROGRESS.md`, and `docs/PROJECT_DECISIONS.md` were not found on `feat/ui-ux-premium` when checked. Do not assume they exist.

## 3. Today's coordination work — 2026-12-21

- Corrected the workflow: no redundant full-repository audit by Claude and Kilo.
- Reconfirmed the role split: Claude = Player/UI; Kilo = Userscripts.
- Checked Kilo's recent audit context: it inspected local `main`, not `feat/ui-ux-premium`; therefore its missing-Player-file observations do not describe the active premium branch and must not trigger duplicate work.
- Checked GitHub: `feat/ui-ux-premium` exists and is 11 commits ahead of `main`, 0 behind.
- Confirmed the Player subtitle and premium UI batches are already recorded in the branch work log; build/device verification remains outstanding.
- Created `docs/AI_WORKFLOW_CHECKLIST.md` and indexed it in `docs/PROJECT_MAP.md` on `feat/ui-ux-premium` (documentation-only commits). No source-code implementation, IPA build, Actions run, PR merge, or release was performed as part of this coordination check.

## 4. Ordered next-step checklist

### Step 1 — Resume Claude's existing Player/UI task
- [ ] Use the same Claude conversation if its context is still available; otherwise use the compact resume prompt below.
- [ ] Claude must first identify the exact last completed Player/UI batch and the exact unfinished task from its conversation context and the project notes.
- [ ] If the interruption point cannot be recovered, Claude must not guess. It should inspect only the relevant checklist/work-log entries and the minimum Player files needed to identify one next task.
- [ ] Implement only one small, clearly scoped Player task after stating its target files and waiting for owner approval if the task differs from the already-approved work.
- [ ] Do not re-audit the whole repository or reread unrelated files.

### Step 2 — Validate Premium Player/UI branch
- [ ] Review the exact diff and commit SHA.
- [ ] Owner manually triggers the unsigned IPA workflow only when ready; AI must not trigger it.
- [ ] Install using the owner's normal signing workflow.
- [ ] Test subtitle loading/display/delay/Off, player controls, scrubber seeking, auto-hide, rotation/fullscreen, and Dark/Light settings screens as applicable.
- [ ] Record each result as PASS / FAIL / NOT TESTED. Fix only confirmed defects in a small batch.

### Step 3 — Download Reliability validation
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

Kilo remains assigned to Userscripts / UserScript Security only. Do not ask it to audit Player/UI or the entire repository. Use the latest approved Userscripts task and current branch/commit, and keep the work read-only unless the owner explicitly approves implementation.

---
This checklist is a coordination record, not proof that builds or device tests passed. Update it after each meaningful batch and keep the latest status explicit.
