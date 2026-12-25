# NovaSurf — Branch & Integration Tracker

Updated: 2026-12-26 (Bangladesh time)
Repository: `thesylusx/EyeLoader`
Canonical code baseline: `main` at `534f452534003d11dd4bbe8585aca4140557e0e8`.

## Integration decisions

Do not merge a branch solely because it contains source commits. Reconcile it with current main, review its exact diff, build that exact candidate, and complete the required owner iPhone regression. Never force-update main. Documentation is canonical on main even when implementation stays on a feature branch.

## Branch inventory

| Branch | Current comparison / purpose | Status and decision |
|---|---|---|
| `integration/download-stability` | 3 commits ahead / 0 behind (diverged after main-only documentation updates) main; exactly three download source files differ from main | Active integration branch and PR #6 head. Source review underway; no Xcode build or owner device test. The previous PR #4 branch was superseded because it contained stale documentation snapshots; PR #6 contains only the three intended source files. |
| `feat/browser-gestures` | 164 ahead / 33 behind main; cumulative tracking, site permissions, HTTPS, pinned/recently-closed tabs, pull-to-refresh, Reader Mode, UA controls and player speed | Source committed but not built/device-tested. Diverged; do not merge directly. Reconcile feature-by-feature after current stability gates. |
| `feat/native-player-completion` | Current-main-based Native AVPlayer lifecycle, safe prewarm/handoff, subtitles, PiP, player settings and docs; 8 source files + 9 documentation files | Draft PR #8. Source-only; no Xcode build or owner iPhone test. Keep Draft until exact-head build and Player regression matrix pass. No Aloha/CSS fullscreen code imported. |
| `feat/advanced-tab-management` | 33 ahead / 33 behind main; Tab Groups, reorder and session persistence | Draft PR #3. Actions run #41 succeeded and owner installed IPA; grouped-tab device regression remains pending. |
| `integration/stability-next`, `integration/stability-current` | Superseded integration branches; stale against main-only documentation commits | PR #4 and PR #5 closed without merge. Keep as history; do not merge. |\n| `fix/webkit-download-resume` | Historical source branch | Superseded by current-main integration; PR #2 closed without merge. Keep as history. |
| `claude/user-agent-switcher` | Initial global UA presets | Superseded; do not merge separately. |
| `claude/desktop-mode-user-agent` | Desktop Mode / UA precedence fix | Relevant code was ported into `feat/browser-gestures`; do not merge separately. |
| `feat/recently-closed-tabs`, `feat/pinned-tabs`, `feat/https-upgrade`, `feat/site-permissions`, `feat/privacy-tracking-protection` | Earlier sequential browser slices | Ancestors of `feat/browser-gestures`; retain as history. |
| `feat/ui-ux-premium` | Premium UI baseline | Historical branch; do not merge independently. |
| `fix/tab-switcher-stable-layout`, `Web-copy` | Other historical branches | Leave untouched until a specific need is established and their diffs are inspected. |

## Open pull requests

- **PR #6 — Download reliability:** Draft, `integration/download-stability` → `main`. GitHub compare currently reports 3 ahead / 0 behind and exactly three changed source files: `DownloadManager.swift`, `DownloadModels.swift`, `WebDownloadHandler.swift`. No build or iPhone test has been run. PR is clean and mergeable; keep Draft until build and device regression pass. Keep Draft.
- **PR #3 — Advanced Tab Management:** Draft, `feat/advanced-tab-management` → `main`. Build run #41 succeeded and owner installed the IPA; group create/move/delete/relaunch regression still needs owner confirmation.
- **PR #8 — Native Player completion:** Draft, `feat/native-player-completion` → `main`. Current-main-based candidate; 8 source files + 9 documentation files. No build, Actions run or iPhone test. Exact-head build and Player regression matrix required; do not merge yet.
- **PR #4:** Closed as superseded, not merged; its stale documentation diff was excluded from PR #6.\n- **PR #2:** Closed as superseded, not merged. Its download source work ultimately appears in PR #6.

## Canonical documentation on main

Keep these records on main and update them when their subject changes:
1. `NovaSurf_FEATURE_IMPLEMENTATION_STATUS.md`
2. `NovaSurf_REMAINING_WORK.md`
3. `DEVELOPMENT_ROADMAP.md`
4. `MASTER_CHECKLIST.md`
5. `PROJECT_STATUS.md`
6. `WORK_LOG.md`
7. `CHANGELOG.md`
8. `PROJECT_MAP.md`
9. `AI_WORKFLOW_CHECKLIST.md`
10. `MASTER_FEATURE_LIST.md`
11. `TAB_MANAGEMENT_PROGRESS.md`

## Work order

1. Complete source review and owner-authorized build/device matrix for PR #6 download reliability (critical Airplane Mode regression).
2. Complete owner device regression for PR #3 Tab Groups.
3. Reconcile the cumulative browser feature batch and run one consolidated build/device regression.
4. Complete the read-only Userscripts bridge security decision; no isolation implementation until architecture approval.
5. Implement customised-sites overview, then JSON backup/restore.
6. Revisit HLS audio/video muxing only after the above gates; begin with feasibility, not implementation.

## Branch hygiene

- Use one active integration branch for the current stability batch; `integration/download-stability` is that branch.
- Avoid branches for tiny unrelated tasks.
- Claude is currently unavailable; do not depend on Claude tasks.
- Keep source, build, and device verification states separate.
- Do not trigger GitHub Actions, merge, release, or tag unless the owner explicitly authorizes it.


Security audit note: the userscript bridge currently runs in the page world. A source-level audit and phased remediation plan are on main in `USERSCRIPT_BRIDGE_SECURITY_AUDIT.md`; no partial security fix was shipped because it would not close the page-world trust boundary.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

## 2026-12-26 — Native Player candidate tracking

- PR #8 is the dedicated Native Player source candidate. It is based on current main and keeps the old Aloha/CSS fullscreen path out of scope.
- Source work is complete for the current Native Player checklist; the only remaining gate in this branch is exact-head compilation/build and owner iPhone acceptance.
- Do not run the manual unsigned IPA workflow or merge without explicit owner authorization.
