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
- [ ] Final file integrity: not tested / no owner conclusion yet.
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
1. Build the feature branch through the manual unsigned IPA workflow and test the matrix above.
2. If successful, audit normal URLSession multipart Range/206 behavior, merge, and background relaunch.
3. If unsuccessful, fix the failing WKDownload lifecycle case before moving to another feature.
