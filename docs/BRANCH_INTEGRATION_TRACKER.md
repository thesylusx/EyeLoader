# NovaSurf — Branch & Integration Tracker

Updated: 2026-12-26 (Bangladesh time)
Repository: `thesylusx/EyeLoader`
Canonical code baseline: `main` at `050f7d6061967da8ccc7fe35089741223c5fa343`.

## Integration decisions

Do not merge a branch solely because it contains source commits. Reconcile it with current main, review its exact diff, build that exact candidate, and complete the required owner iPhone regression. Never force-update main. Documentation is canonical on main even when implementation stays on a feature branch.

## Branch inventory

| Branch | Current comparison / purpose | Status and decision |
|---|---|---|
| `integration/download-stability` | 3 commits ahead / 0 behind main; exactly three download source files differ from main | Active download reliability branch and PR #6 head. Source review completed at a preliminary level; no Xcode build or owner device test. Keep Draft. |
| `feat/native-player-completion` | 66 ahead / 0 behind main; Native Player lifecycle, handoff, subtitles, PiP, controls and settings | Draft PR #8. Source-only; no current-head Xcode build or owner iPhone test. Review and validate separately; HLS downloader muxing is out of scope. |
| `feat/browser-gestures` | 164 ahead / 77 behind main; cumulative tracking, site permissions, HTTPS, pinned/recently-closed tabs, pull-to-refresh, Reader Mode, UA controls and player speed | Source committed but not built/device-tested. Diverged; do not merge directly. Reconcile feature-by-feature after current stability gates. |
| `feat/advanced-tab-management` | 33 ahead / 77 behind main; Tab Groups, reorder and session persistence | Legacy Draft PR #3. Run #41 succeeded and owner installed IPA; one later commit is documentation-only. Source was ported without code changes to clean current-main PR #9; do not merge this diverged branch directly. |
| `integration/stability-next`, `integration/stability-current` | Superseded integration branches; stale against main-only documentation commits | PR #4 and PR #5 closed without merge. Keep as history; do not merge. |\n| `fix/webkit-download-resume` | Historical source branch | Superseded by current-main integration; PR #2 closed without merge. Keep as history. |
| `claude/user-agent-switcher` | Initial global UA presets | Superseded; do not merge separately. |
| `claude/desktop-mode-user-agent` | Desktop Mode / UA precedence fix | Relevant code was ported into `feat/browser-gestures`; do not merge separately. |
| `feat/recently-closed-tabs`, `feat/pinned-tabs`, `feat/https-upgrade`, `feat/site-permissions`, `feat/privacy-tracking-protection` | Earlier sequential browser slices | Ancestors of `feat/browser-gestures`; retain as history. |
| `feat/ui-ux-premium` | Premium UI baseline | Historical branch; do not merge independently. |
| `fix/tab-switcher-stable-layout`, `Web-copy` | Other historical branches | Leave untouched until a specific need is established and their diffs are inspected. |

## Open pull requests

- **PR #6 — Download reliability:** Draft, `integration/download-stability` → `main`. Exactly three changed source files: `DownloadManager.swift`, `DownloadModels.swift`, `WebDownloadHandler.swift`. Preliminary source review completed; no current-head build or iPhone test. Keep Draft.
- **PR #9 — Tab Groups on current main:** Draft, `integration/tab-groups-current-main` → `main`. Three source files only. Code is identical to the app-source state that passed owner-triggered build run #41 and was installed by the owner; only documentation changed after that tested source commit on PR #3. PR #9 is a fresh current-main port and has not itself been built or device-tested. Required: exact-head Release build and Tab Groups/session restore regression.
- **PR #8 — Native Player:** Draft, `feat/native-player-completion` → `main`. 66 commits ahead / 0 behind. Source-only; no current-head build or device regression. Keep separate from HLS muxing.
- **PR #3 — Advanced Tab Management:** Legacy Draft, `feat/advanced-tab-management` → `main`; 33 ahead / 77 behind. Do not merge directly; PR #9 is the clean current-main source port.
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


## 2026-12-26 — Current-main Tab Groups port

Created `integration/tab-groups-current-main` from main at `050f7d6061967da8ccc7fe35089741223c5fa343`. Ported only `BrowserManager.swift`, `BrowserTab.swift`, and `TabSwitcherView.swift` from the source state tested by owner-triggered run #41 (`1806786048118a8ae5ddf3251afe29695aaaa5d3`). The original branch has exactly one commit after that tested source state, and it changes only `TAB_MANAGEMENT_PROGRESS.md`. Main changes since the original branch base do not touch the three ported source files. Opened Draft PR #9. It has not been built or device-tested; do not merge until the exact PR #9 head passes both.