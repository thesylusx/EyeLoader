# NovaSurf — Development Work Log

Chronological implementation record. Status labels: PREPARED, PUSHED, CI PASS, DEVICE PASS, BLOCKED, REJECTED.

## 2026-12-20 — Batch 001: WKDownload resume + project control

Branch: fix/webkit-download-resume
Code commit: 8af9550b465a8dbc1a076ce006fd7584710aaec8
Baseline: main / 8360e0d58a04ca6fa6c69af60f9711e96295a3ee
Trigger: owner-reported failure on NovaSurf 0.3.3 (36): 900.36 MB page-triggered .m4v interrupted by Airplane Mode; WebKit reported network lost; Retry restarted at 0%.

### Source findings
- WebDownloadHandler previously ignored didFailWithError resumeData and deleted the temporary directory.
- DownloadManager.resume converted WebKit rows to normal URLSession, potentially losing cookies, referer, POST body, and one-time URL context.
- Resume data must stay outside items.json. URLSession multipart and HLS are separate paths.

### Changes
- [x] Capture optional resume data from WKDownload.cancel and delegate failure callbacks.
- [x] Store WebKit resume data separately from items.json and resume through the originating WKWebView.
- [x] Reattach WKDownloadDelegate and preserve the original expected entity size.
- [x] Use unique temporary destinations and clean stale temp directories.
- [x] Retain at most three WebViews; older resume records are evicted to bound memory.
- [x] Keep HLS separate and preserve a fresh URLSession fallback when WebKit cannot resume.
- [x] Add roadmap/work log and synchronize status, checklist, changelog, notes, and source map.

### Verification
- [x] Swift frontend syntax parse passed for all Swift source files.
- [ ] XcodeGen + iOS Release build (requires macOS GitHub Actions).
- [ ] iPhone Airplane Mode interruption, Pause/Resume, repeated interruption, Remove, background, relaunch, final file size/openability.

### Boundaries and risks
- Apple documents WKWebView.resumeDownload(fromResumeData:) for failed or canceled downloads. The original WebView is retained while a resume token is available; retention is bounded to three records.
- This design does not promise resume after process death/relaunch; stale WebKit resume files are discarded on app launch.
- WebKit may return nil resume data. A fresh URLSession fallback may fail for one-time, cookie-bound, or POST-only links.
- Syntax parsing is not an iOS build; actual transfer continuity requires device tests.

### Next batch
1. Build the feature branch through the manual unsigned IPA workflow and test the matrix above.
2. If successful, audit normal URLSession multipart Range/206 behavior, merge, and background relaunch.
3. If unsuccessful, fix the failing WKDownload lifecycle case before moving to another feature.

## 2026-12-25 — Main documentation consolidation and branch governance

### Main-branch documentation
- Added the canonical 24-feature inventory, remaining-work list, AI workflow checklist, master feature list, branch integration tracker, and tab-management progress record to main.
- Updated roadmap, master checklist, project status and work log to record the actual state of feature branches and verification gates.
- Confirmed the detailed feature status existed only on a feature branch; copied it to main so progress is not hidden outside the default branch.

### Branch integration audit
- Current main head at audit: `3c6a01dd4bf1a116ce44346f368ca51e26aa8150`.
- `feat/browser-gestures` compares as 164 ahead / 9 behind main from the shared merge base; it must be reconciled before PR review.
- `fix/webkit-download-resume` compares as 78 ahead / 9 behind main; Draft PR #2 still requires exact-branch build and device verification.
- `feat/advanced-tab-management` compares as 33 ahead / 9 behind main; Draft PR #3 has a recorded successful run #41 and owner installation, but grouped-tab device regression remains pending.
- Claude's User-Agent work has been ported into `feat/browser-gestures`; it will not be merged as a separate duplicate branch.
- No feature branch or PR was merged in this pass. No workflow was triggered.

### Next implementation order
Download reliability → tab management → consolidated browser regression → userscript bridge security → customised-sites overview and backup/restore → HLS feasibility. Player-only work is paused unless a critical defect is found.

## 2026-12-25 — Download reliability ported to current-main integration branch

- Created `integration/download-stability` from current main head `bb9c58a23547a3cead585e004686a494ccbeb7a1`.
- Ported `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift` from the older `fix/webkit-download-resume` branch after comparing current main and source. The download source files had no conflicting main-only changes in the reviewed comparison.
- Preserved separate URLSession direct downloads, WebKit page-click downloads, and HLS paths.
- No Xcode build, GitHub Actions run or iPhone test was performed. Do not merge until the full download test matrix passes.


## 2026-12-25 — Download PR consolidation

- Opened Draft PR #6 from `integration/download-stability` to `main`. It is based on current main, 15 commits ahead / 0 behind, reports mergeable=true, and changes only `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift`.
- Closed old Draft PR #2 as superseded (not merged) after porting its three source files into the current-main integration branch. Added a comment linking PR #6; the old feature branch remains as history.
- PR #6 remains Draft. No XcodeGen/iOS Release build, Actions workflow, or owner device test has been run.


## 2026-12-25 — Userscript bridge security audit

- Inspected `UserScriptBridge.swift`, `UserScripts.swift`, and `BrowserManager.swift` on the current-main integration baseline.
- Confirmed the native `eyeloaderGM` handler and userscript wrappers currently use the page world; native checks validate token/script/enabled state but do not visibly validate live WebView membership, native @match/@exclude scope, @noframes frame restrictions, or expected content world.
- Recorded the trust-boundary risk and a phased remediation plan in `USERSCRIPT_BRIDGE_SECURITY_AUDIT.md`.
- No security code was changed: a partial token/origin patch would not solve page-world tampering. The next implementation should move privileged userscript execution and its native handler into a dedicated named WKContentWorld, with a tested unsafeWindow compatibility plan.


## 2026-12-26 — Live state reconciliation and source review

- Rechecked live GitHub comparisons against main at `534f452534003d11dd4bbe8585aca4140557e0e8`.
- `integration/download-stability` is 3 ahead / 0 behind main and changes only `DownloadManager.swift`, `DownloadModels.swift`, and `WebDownloadHandler.swift`; this is the active PR #6 candidate.
- `feat/browser-gestures` is 164 ahead / 33 behind main; do not merge directly. `feat/advanced-tab-management` is 33 ahead / 33 behind main; PR #3 still needs device regression.
- Began source-level review of PR #6 download lifecycle, resume/task identity, range validation, fallback and merge paths. This is not a build or test result; no confirmed source defect has yet been promoted to a code change.
- Corrected main-branch status records to use the live commit/branch comparisons and current PR status. No Actions workflow was triggered; no branch was merged.
- Next gate: owner-authorized exact-head IPA build and iPhone download regression matrix, then PR #3 Tab Groups regression.


## 2026-12-26 — PR #6 divergence discovered after docs consolidation

- Recompared PR #6 after the main documentation commits. It now compares 3 commits ahead / 0 behind main, is reported not mergeable, and includes eight diff files: three intended download source files plus five stale documentation files.
- Do not merge PR #6 as-is. Preserve the three source files only and reconcile the PR against current main so canonical documentation on main is not overwritten.
- No code was changed and no Actions/build/device test was run in response to this discovery.


## 2026-12-26 — Clean current-main download PR created

- Created `integration/download-stability` from latest main and ported exactly three source files from the prior candidate.
- Live compare: 3 commits ahead / 0 behind; exactly three source files changed. GitHub reports mergeable=true.
- Opened Draft PR #6: `https://github.com/thesylusx/EyeLoader/pull/5`.
- Closed PR #4 without merging because its branch included stale documentation snapshots and diverged after main documentation updates. PR #2 remains superseded and closed.
- No Xcode build, GitHub Actions run, or owner device test has been performed.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.

## 2026-12-26 — Native Player source completion batch

- Created feat/native-player-completion from current main 050f7d6061967da8ccc7fe35089741223c5fa343; no old branch was merged.
- Ported only native AVPlayer lifecycle/subtitle/background work from the stale browser feature branch. CSS fullscreen and Aloha player code were not imported.
- Added per-tab AVPlayer ownership/reuse keyed by media URL + request headers; release on tab switch and page navigation.
- Added conditional prewarm while the page continues playing, deferred audio-session activation, safe final-position handoff, and fallback paths that avoid double audio.
- Added SRT/WebVTT file import, parser/controller/overlay, subtitle delay and enable/disable.
- Added native AVPlayer PiP following the existing setting, preserving its layer during background transition, press-and-hold 2x and horizontal swipe-to-seek with live preview.
- Exposed the Native Player enable switch in Settings > Player & Media and made script refresh respect it.
- Restricted native player to explicit AVPlayer-supported file extensions; unsupported containers remain available through Quick Look.
- No Swift syntax check, XcodeGen/iOS Release build, GitHub Actions run, merge or owner iPhone test was performed.
