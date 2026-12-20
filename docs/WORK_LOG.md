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
- [x] Owner reports GitHub Actions IPA workflow succeeded and the resulting IPA was installed. Exact run ID and installed version/build were not provided.
- [x] Owner device test: Pause → Resume works.
- [~] Owner device test: Airplane Mode interruption recovery works on some sites, not others (PARTIAL PASS; server/site dependent).
- [x] Owner later confirmed the downloaded file works correctly in practical use (functional integrity PASS; trusted SHA-256 comparison not performed).
- [ ] Repeated interruptions, Remove during pause/resume, background behavior, app termination/relaunch, and temporary-file cleanup.

### Updated next step
- Audit the ordinary URLSession multipart engine before expanding browser features.
- Verify that each part's HTTP 206 response has the exact expected Content-Range, and that parallel parts belong to the same remote object (strong ETag / Last-Modified validation where available).
- Verify merge integrity and background recovery, then define a small owner iPhone test matrix.

### Boundaries and risks
- Apple documents WKWebView.resumeDownload(fromResumeData:) for failed or canceled downloads. The original WebView is retained while a resume token is available; retention is bounded to three records.
- This design does not promise resume after process death/relaunch; stale WebKit resume files are discarded on app launch.
- WebKit may return nil resume data. A fresh URLSession fallback may fail for one-time, cookie-bound, or POST-only links.
- Syntax parsing is not an iOS build; actual transfer continuity requires device tests.

### Next batch
1. Continue source audit of normal URLSession multipart Range/206 behavior, merge, and background relaunch.
2. Accumulate related safe source changes and update the master status documents.
3. Run the manual unsigned IPA workflow only at a meaningful combined device-test gate explicitly approved by the owner.


## 2026-12-20 — Batch 002: Multipart range integrity hardening

Branch: `fix/webkit-download-resume`
Commits:
- `39f5b80e72ea00bac94eeab73b69133acd8d21bf` — persist range validator metadata.
- `08b49835c621a2a13d14d28979d1ee16aad67fe2` — validate Content-Range and use If-Range.
- `2c3ea24516c73e25934de873cd91dd7e2c281823` — refresh expected size when falling back to a full response.

### Audit findings
- The multipart engine previously required HTTP 206 and checked the downloaded part byte count, but did not verify that the server's Content-Range actually matched the requested byte boundaries.
- The probe did not retain a representation validator, so separate parts could theoretically come from different versions of a changing remote file while still having matching lengths.
- Final merge already checks the total byte count, but a byte count alone cannot prove byte-for-byte correctness.

### Changes
- [x] Persist optional range-validator metadata in DownloadItem; old items.json entries remain compatible because the new fields are optional.
- [x] Capture a strong ETag when available, otherwise Last-Modified.
- [x] Send If-Range with new multipart part requests when a validator is available.
- [x] Parse and validate each 206 Content-Range: expected start (or a later resume offset), exact end, and exact total entity size.
- [x] Reject suspicious/mismatched range responses and fall back to a single-stream request rather than merging untrusted parts.
- [x] Refresh expected size from a full identity-encoded 200 response or a valid Content-Range total when falling back.
- [x] Keep WKDownload and HLS paths separate.

### Verification
- [x] Reviewed the updated source sections and checked the new Swift parsing expression with the local Swift frontend parser.
- [ ] Full-project Swift parse against the exact updated branch snapshot.
- [ ] XcodeGen / iOS Release build through the owner's manual GitHub Actions workflow.
- [ ] Device test with a known multi-range server and a server that ignores Range.
- [ ] Final file openability / complete playback; trusted checksum comparison only where the source supplies a trusted hash.

### Boundaries and risks
- These changes are pushed but not yet built or tested on the iPhone.
- If a server provides no strong ETag or Last-Modified, exact Content-Range validation still applies, but cross-part representation consistency cannot be fully proven.
- A local SHA-256 value is useful as a fingerprint, but without a trusted source hash it does not independently prove the downloaded file is correct.
- If a server rejects range requests or its validator changes, the engine may fall back to a slower single-stream download for correctness.

### Next batch
1. Complete source audit of task suspension, retry/recovery, stale range handling, and multipart fallback.
2. Keep source-level and isolated parser verification separate from build/device verification.
3. Reserve the next IPA workflow for the combined direct-link Pause/Resume + multipart integrity + recovery test gate, with owner approval.


## 2026-12-20 — Owner clarification: final file integrity test

- [x] Owner confirms the previous installed build's final downloaded file works correctly.
- [x] Record functional final-file integrity as **PASS** based on owner confirmation.
- [ ] Trusted SHA-256 comparison was not performed; this is not required to accept the owner's practical PASS.
- Testing distinction: functional integrity (file opens/plays and appears complete) is separate from cryptographic checksum verification.
- Workflow policy clarified by owner: do not run GitHub Actions after every small commit. Accumulate several related, safe commits; run a new IPA build only when a meaningful device-test gate is reached. Never trigger the workflow without explicit owner instruction.


## 2026-12-20 — Owner device observations and Batch 003 pause strategy

### Owner-reported test results
- TestFile.to page-click download: the download enters NovaSurf's list. On Pause, the row reports “WebKit could not create resume data. Retry will start a new request.” Retry therefore starts a fresh request for this test.
- TestFile.to direct-link download pasted into “Paste a direct file link”: the download starts. On Pause, the installed build showed “Paused • 12.3 MB” and “Restarts from the beginning”. The exact installed build SHA and response validator headers were not captured.
- These results are not a device test of the latest source changes below. The owner has not authorized a new workflow run; none was triggered.

### Source audit
- Normal URLSession items use a background URLSession and split large range-capable files into multiple download tasks.
- The previous Pause path cancelled those tasks with cancel(byProducingResumeData:). The UI's restart hint was inferred from the presence of per-part resume-data files; a nil token left no resumable state.
- Apple documents that a URLSession download is resumable only when the resource is unchanged, the request is HTTP(S) GET, the server provides ETag or Last-Modified, supports byte ranges, and the temporary file remains available. Background URLSession transfers are managed separately from the app process. See Apple documentation cited in the project discussion.
- For explicit user Pause in this background-session architecture, retaining and suspending the existing tasks is a safer strategy than cancelling them and depending on a manual resume-data token.

### Changes pushed to fix/webkit-download-resume
- [x] Pause suspends the existing background URLSession tasks in place instead of cancelling them for manual resumeData.
- [x] Resume enters the normal max-active scheduler, then reactivates the same suspended tasks; if iOS no longer has a task for an unfinished part, that part is recreated from its original range.
- [x] Startup reconciliation keeps tasks belonging to paused items suspended and resumes tasks belonging to active items.
- [x] Guard the asynchronous pause operation so an immediate Resume tap cannot race task suspension.
- [x] Keep cancellation for remove/fallback paths; keep resumeData handling for recoverable network failures.
- [x] Update the row hint to explain that iOS-retained transfer state will be reused, while unavailable tasks may restart.

### Verification and boundaries
- [x] Source-level review of the changed pause, resume, reconciliation, and cancellation paths.
- [ ] Full-project Swift parse and XcodeGen/iOS Release build.
- [ ] Device test: direct 1 GB link Pause → Resume without restarting from zero.
- [ ] Device test: pause, close/reopen app without force-quit, then Resume; test force-quit separately because iOS may cancel background transfers after a force-quit.
- [ ] Device test: page-click TestFile.to nil-resume fallback; confirm retry behavior and no orphan temp files.
- No GitHub Actions workflow was run. Build/device verification remains pending and requires the owner's explicit approval at a combined test milestone.

## 2026-12-20 — Batch 004: Multipart stale-range and validator hardening

### Source audit findings
- A fresh HTTP 416 response was previously treated as a generic retryable part failure. Repeating the same stale byte range cannot reliably recover when the remote representation has changed or the range is no longer satisfiable.
- The previous validator comparison only detected a changed ETag / Last-Modified when the response included that header; a missing validator echo was silently accepted even though the probe had supplied a validator.
- When a range plan fell back but the fallback response did not provide a trustworthy new total size, the previous known size could remain stale and incorrectly reject a complete single-stream response.

### Changes pushed to fix/webkit-download-resume
- [x] When the probe captured a strong ETag or Last-Modified, require each multipart 206 response to echo the same value. Missing or changed validator triggers safe single-stream fallback.
- [x] Handle a fresh HTTP 416 by abandoning the split-range plan and starting a new single-stream request.
- [x] Parse a valid unsatisfied Content-Range (bytes */N) from HTTP 416 and use N as the new expected size.
- [x] Clear stale expected-size metadata when fallback cannot obtain a trustworthy new total.
- [x] Keep a resumed 416 separate: discard its stale resume token and retry that part from its original range before considering full fallback.
- [x] Update master feature inventory, checklist, roadmap, project status, and changelog.

### Verification
- [x] Isolated Swift harness tested valid 206 ranges, malformed/out-of-bounds ranges, and valid/invalid 416 Content-Range values; all cases passed.
- [ ] Full-project Swift parse against the exact branch head.
- [ ] XcodeGen / iOS Release build.
- [ ] Owner iPhone test: direct-link Pause → Resume, 416/stale-range fallback, and multipart final-file integrity.
- No GitHub Actions workflow was run. These changes remain source-only and require the combined device-test gate approved by the owner.

## 2026-12-20 — Batch 005: Startup recovery and artifact integrity

### Source audit findings
- A persisted part marked done was previously trusted if its path existed; a truncated or replaced file could survive startup until merge, and same-size corruption would remain undetectable by size alone.
- A process interruption between URLSession's temporary-file callback and the main-thread part commit could leave an untracked `.dl` file in the part directory.
- A process interruption during merge could leave `merged.tmp`; it is safe to rebuild from verified part files.
- Process-local WKDownload cannot resume after relaunch, so its dedicated temporary download root may contain abandoned partial files.
- UUID part directories with no corresponding retryable normal-download row are orphaned and can be removed.

### Changes pushed to fix/webkit-download-resume
- [x] On recovery, verify every persisted completed part exists and matches both its recorded byte count and its planned expected length when known.
- [x] Reset invalid completed-part metadata and remove the bad part/resume files so the scheduler fetches that part again.
- [x] Remove orphaned UUID part directories, uncommitted `.dl` files, and interrupted `merged.tmp` files while preserving retryable part files and valid resume data.
- [x] Clear the dedicated `EyeLoaderWeb` temporary root on process relaunch because the originating process-local WKDownload cannot be resumed.
- [x] Update project status, feature inventory, checklist, and roadmap.

### Verification
- [x] Isolated Swift harness passed matching, truncated, replaced, missing, and unknown-length completed-part size cases.
- [x] Recovery-helper Swift syntax parse passed; cleanup behavior harness confirmed retryable part/resume files are preserved while `.dl`, `merged.tmp`, orphan, and completed-row folders are removed.
- [ ] Full-project Swift parse against the exact branch head.
- [ ] XcodeGen / iOS Release build.
- [ ] Device verification of pause/relaunch, orphan cleanup, and completed-part recovery.
- No GitHub Actions workflow was run. All latest changes remain source-only.

## 2026-12-20 — Branch synchronization and remaining source audit

### Safe main synchronization
- [x] Rechecked PR #2 and compared `main` with `fix/webkit-download-resume`.
- [x] Confirmed the one-commit divergence was Git ancestry only: `main`'s merge commit and its second parent `c1c595743a0f118f710feeab42a6cd8839d6b521` have the same tree `2a6fc43e561d2546ce07c81a149c9439bb0647c7`.
- [x] Added a two-parent merge commit on the feature branch using the existing feature-branch tree; no source files were overwritten and `main` was not modified.
- [x] Verified the feature branch is now 52 commits ahead and 0 behind `main`; PR #2 reports mergeable=true and remains Draft/open.
- Merge synchronization commit: `f7d75bf679ad04d11028251c9a237e23ab9f8c1f`.

### Source audit checkpoint
- [x] Re-read current DownloadManager startup sanitization, artifact cleanup, URLSession task reconciliation, Pause/Resume scheduling, part validation, fallback, merge, and delegate completion paths.
- [x] Re-read WebDownloadHandler page-click pause, resume, failure, completion, and temporary-directory lifecycle.
- [x] No additional source edit was made from this pass because no confirmed defect was established that justified changing the transfer state machine without an executable iOS test.
- [ ] Full-project Swift parse, XcodeGen / iOS Release build, and real-device validation remain outstanding.
- [ ] Continue targeted audit of cancellation/fallback race behavior and exact URLSession task lifecycle before the combined IPA test gate.
- Workflow was not run; PR was not marked Ready and was not merged.


## 2026-12-20 — Batch 006: URLSession task identity and late-callback isolation

### Audit finding
- Download tasks were identified only by `downloadUUID#partIndex`. During retry or a multipart-to-single-stream fallback, an old task can still deliver a delegate callback after its replacement has started for the same part.
- Because both tasks shared the same key, a late callback from the old task could remove the replacement's live/progress marker. This could make the scheduler start duplicate work or misreport progress.
- The old fallback path also depended on callback ordering to clear a part's live marker before replacement work could proceed.

### Changes pushed to `fix/webkit-download-resume`
- [x] Give every URLSession part task a unique task identity: download UUID + part index + per-task UUID.
- [x] Keep parsing backward compatible with already-running tasks using the previous two-component task description.
- [x] Prevent a new task from starting when any live task already exists for that same part.
- [x] During Resume, match retained URLSession tasks by part index, resume existing tasks, and create only genuinely missing part tasks.
- [x] Aggregate progress across unique task identities belonging to the same part.
- [x] Late callbacks now remove only their own task identity, not a replacement task's marker.
- [x] Reject HTTP 206 from a full-file (non-Range) request so a late multipart response cannot be mistaken for a complete file when the expected size is unknown.

### Verification
- [x] Isolated Swift harness passed unique identity generation, legacy task-key parsing, same-part replacement isolation, and progress aggregation.
- [x] Isolated harness passed `swiftc -frontend -parse`.
- [ ] Full-project Swift parse against the exact branch head.
- [ ] XcodeGen / iOS Release build and owner iPhone verification.
- No GitHub Actions workflow was run; no PR merge or Ready-for-review transition was made.

### Remaining boundary
- This is a source-level race hardening, not proof of correct behavior on iOS. Background URLSession callback ordering, task restoration, and transfer continuity still require the combined device-test gate.

## 2026-12-20 — Batch 007: Asynchronous task lifecycle race guards

### Audit findings
- `suspendTasks(for:)` and `resumeSuspendedTasks(for:)` performed task state changes from an asynchronous `getAllTasks` callback without rechecking the current row state. A Pause or Remove transition could occur while the task snapshot was pending, making the snapshot stale.
- `cancelTasks(for:)` matched tasks only by download UUID inside its asynchronous callback. During multipart-to-single-stream fallback or a quick retry, a replacement task for the same download could be created before that callback ran; the broad UUID match could cancel the replacement too.

### Changes pushed to `fix/webkit-download-resume`
- [x] Move pause/resume task state changes onto the main queue and recheck the download row's current status before acting on the asynchronous task snapshot.
- [x] Ignore cancelling tasks when deciding whether an unfinished part is still represented by a retained task, but keep completed tasks represented until their queued delegate callback can commit the temporary file (avoids starting a duplicate part too early).
- [x] Capture exact live task identities before the asynchronous cancellation snapshot and cancel only those identities, so a later replacement task is not swept up by an old cancellation request.

### Verification and boundaries
- [x] Source-level control-flow review of the three asynchronous task lifecycle methods.
- [x] Isolated Swift race harness passed replacement-task cancellation isolation, cancelling-task exclusion, stale-row guard, and current-task retention.\n- [x] The three changed lifecycle methods passed an isolated `swiftc -frontend -parse` syntax check (not a full-project parse).
- [ ] Full-project Swift parse against the exact branch head.
- [ ] XcodeGen / iOS Release build and owner iPhone verification.
- This batch is source-only. No GitHub Actions workflow was run; no PR merge or Ready-for-review transition was made.

## 2026-12-20 — Batch 008: Final download lifecycle audit

### Scope reviewed on the current feature branch
- Downloads/NetworkAutoResume.swift: NWPathMonitor transitions, eligibility filtering, retry cap, and dispatch back to the normal DownloadManager resume path.
- Downloads/DownloadFlight.swift: published aggregate progress and animation-only coordination; no download-state mutation.
- Downloads/DownloadManager.swift: startup reconciliation, pause/resume/remove, queue scheduling, task identity, retry/fallback, merge, URLSession delegate completion, and legacy task-description parsing.
- Downloads/WebDownloadHandler.swift: WKDownload adoption, pause/resume token ownership, bounded retained WKWebViews, removal, destination cleanup, and failure/completion callbacks.
- Downloads/DownloadModels.swift and Downloads/HLSDownloader.swift: persisted state compatibility and separation of HLS from the normal file engine.

### Audit outcome
- [x] Confirmed page-click WKDownload, HLS, and direct-link background URLSession remain separate paths; no competing download manager was found in the reviewed scope.
- [x] Confirmed task-description parsing accepts both legacy two-component and current unique-identity keys.
- [x] Traced late callback behavior for removed, failed, paused, fallback, and replacement tasks.
- [x] Traced process-relaunch handling: persisted normal-download rows are reconciled against background URLSession tasks; process-local WebKit resume state is intentionally discarded.
- [x] Traced HLS cancellation separately; it remains foreground-oriented and does not enter the normal file engine.
- [x] No additional source change was justified by this pass. Remaining uncertainties are iOS runtime / background URLSession behavior and require a built IPA; speculative state-machine edits without device evidence would add risk.

### Known boundaries retained
- NetworkAutoResume's five-attempt counter is in-memory and therefore resets after process relaunch; this is a per-process cap, not a durable lifetime cap.
- Same-size corruption is not detected by persisted-part byte-count checks; a trusted checksum is needed for cryptographic integrity.
- WKDownload resume depends on WebKit returning resume data and retaining the originating WKWebView in the current process.
- HLS remains foreground-oriented and is not covered by background URLSession multipart recovery.

### Verification status
- [x] Source review completed for the remaining download lifecycle scope on the current branch.
- [ ] Full-project Swift parse against the exact branch head.
- [ ] XcodeGen / iOS Release build.
- [ ] Owner iPhone combined test gate.
- No GitHub Actions workflow was triggered. PR #2 remains Draft/open; no merge or Ready-for-review transition was made.