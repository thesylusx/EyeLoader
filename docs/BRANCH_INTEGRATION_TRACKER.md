# NovaSurf — Branch & Integration Tracker

Updated: 2026-12-25 (Bangladesh time)
Repository: `thesylusx/EyeLoader`
Canonical code baseline: `main`.

## Why branches are not being merged blindly

GitHub compare shows the shared merge base is `9d07e3a7d0d96c7b80a79e516b0a32591da53168`, while current `main` is `3c6a01dd4bf1a116ce44346f368ca51e26aa8150`. Several feature branches are 9 commits behind main and have diverged. Reconcile each branch with current main, inspect its diff, build the exact candidate and complete owner device regression before merging. Never force-update main.

## Branch inventory

| Branch | Purpose | Status / decision |
|---|---|---|
| `feat/browser-gestures` | Tracking cleanup, site permissions, HTTPS preference, pinned/recently-closed tabs, pull-to-refresh, Reader Mode, User-Agent, player speed 4x | Source committed; no Xcode build/device test. 164 ahead / 9 behind main; reconcile before PR. |
| `integration/stability-next` | Current-main integration for download reliability and next stability batch | Created from current main; three download source files ported and reviewed. No build/device test yet. Use this as the single active integration branch. |\n| `fix/webkit-download-resume` | Original WKDownload and URLSession download reliability | Source ported into `integration/stability-next`; Draft PR #2 is now a historical source branch and should not be merged separately. |
| `feat/advanced-tab-management` | Tab Groups, reorder, session persistence | Draft PR #3; Actions run #41 passed and owner installed IPA; grouped-tab device regression pending. Do not merge yet. |
| `claude/user-agent-switcher` | Initial global UA presets | Superseded by cumulative feature branch; do not merge separately. |
| `claude/desktop-mode-user-agent` | Desktop Mode/UA precedence | Relevant code ported into cumulative feature branch; do not merge separately. |
| `feat/recently-closed-tabs`, `feat/pinned-tabs`, `feat/https-upgrade`, `feat/site-permissions`, `feat/privacy-tracking-protection` | Earlier sequential browser slices | Ancestors of `feat/browser-gestures`; track via cumulative branch. |
| `feat/ui-ux-premium` | UI baseline | Historical ancestor; no separate merge. |
| `fix/tab-switcher-stable-layout` | Tab switcher fixes | Audit diff before decision. |
| `Web-copy` | Unknown purpose | Leave untouched until inspected. |

## Open PRs

- PR #2 is Draft/open. The PR description says full-project parse, XcodeGen/iOS Release build and device testing of the latest exact source are pending.
- PR #3 is Draft/open. The PR description records successful Actions run #41 and owner installation, but grouped-tab device regression remains pending.

## Canonical documentation policy

All project documentation must be committed to main even when implementation code remains on feature branches. The canonical set is:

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

## Next work order

1. Build and test download reliability on `integration/stability-next` (critical real-device failure; source ported from PR #2).
2. Reconcile and regression-test Tab Groups (PR #3).
3. Run one consolidated iOS build and owner device regression for the browser feature batch.
4. Audit userscript bridge security before adding privileged GM APIs.
5. Complete customised-sites overview and JSON backup/restore.
6. Return to HLS only after download reliability and browser/security gates; start with feasibility, not muxer implementation.

## Branch hygiene

- One integration branch per coherent release batch; `integration/stability-next` is the active branch for this cycle. Avoid a branch for every tiny feature.
- Start feature work from current main or the active integration branch; synchronize with main before PR review.
- Never force-update main.
- Do not merge Draft PRs or unverified branches.
- Do not trigger GitHub Actions unless the owner explicitly asks.
- Keep source, build and device verification states separate.