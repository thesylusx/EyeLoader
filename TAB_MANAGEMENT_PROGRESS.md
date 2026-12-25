# Tab Management Development Progress

Product: NovaSurf (repository: EyeLoader)
Working branch: `feat/advanced-tab-management`
Pull request: #3 — https://github.com/thesylusx/EyeLoader/pull/3
Last verified branch head after Batch 007 review: `943414d7af1361855e965413fa1846c3c7e945aa`

## Overall status

- [x] Batch 001 — Duplicate and Recently Closed Tabs (source implemented)
- [x] Batch 002 — Tab Reordering (source implemented; forward-drop index correction committed)
- [x] Batch 003 — Tab Groups architecture and backward-compatible migration plan (documented)
- [x] Batch 004 — Persistent Tab Groups data model and session migration (source implemented; focused model checks passed)
- [x] Batch 005 — Group management operations and tab lifecycle integration (source implemented; focused logic check passed)
- [x] Batch 006 — Tab Switcher grouped UI and cross-group interactions (source implemented; device testing pending)
- [x] Batch 007 — Persistence/migration regression tests and source validation (focused isolated checks + current-branch static review)
- [ ] Batch 008 — Full iOS build and real-device verification

## Batch 001 — Duplicate and Recently Closed Tabs

Status: implemented in source; full iOS build and real-device verification pending.

### Changes
- Added `RecentlyClosedTab` snapshots containing URL, title, home-page state, and close time.
- Added persistent Recently Closed storage using the existing `Persistence` helper.
- Retains the 20 most recently closed tabs.
- Added `BrowserManager.duplicateTab(_:)`. It opens the same current HTTP(S) URL in a new tab; it intentionally does not clone WebKit back/forward history, form state, or in-page playback state.
- Added `BrowserManager.restoreRecentlyClosed(_:)` for restoring the newest or a selected closed tab.
- Closing a tab records a lightweight snapshot; it does not retain the old WKWebView.
- Added Tab Switcher menu actions for Duplicate Active Tab, Undo Close Tab, and Recently Closed.
- Close All remains separate and does not populate Recently Closed with every tab.

### Compatibility and safety
- Existing saved-session model and its decoding format are unchanged.
- New Recently Closed data uses a separate UserDefaults key, so existing session data is not migrated or rewritten.
- Only HTTP(S) URLs are restored as page URLs. Tabs without a restorable web URL reopen as a new tab.
- The existing WKWebView lifecycle, tab session restore flow, download handling, and parent-tab behavior remain unchanged.

### Validation
- GitHub source diff reviewed: only `BrowserManager.swift` and `TabSwitcherView.swift` changed for this batch.
- Isolated Swift type-check of the new snapshot and manager logic: passed.
- Full Xcode/iOS build: not run (no macOS/Xcode environment).
- Real iPhone test: pending.
- No GitHub Actions workflow or IPA build was triggered.

## Batch 002 — Tab Reordering

Status: implemented in source; forward-drop insertion correction committed; full iOS build and real-device verification pending.

### Changes
- Added native drag-and-drop reordering in the Tab Switcher using a dedicated drag handle and per-card drop delegate.
- Added menu actions to move the active tab to the beginning or end.
- Added VoiceOver actions to move an individual tab to the beginning or end.
- Reordering moves the existing BrowserTab object in the array; it does not recreate the WKWebView or change the active tab identity.
- Corrected forward-drop insertion semantics: dropping onto a card places the dragged tab before that card, accounting for the source removal shifting the target index.
- Avoids redundant array reassignment when the dragged tab is already immediately before the target.

### Validation
- Source-level walkthrough of forward and backward drop-index cases: expected final insertion indices confirmed.
- Isolated reorder logic checks previously passed for array movement, activeTabID preservation, object identity, and invalid IDs.
- Full Xcode/iOS build: not run.
- Real iPhone drag/drop, scrolling, swipe-to-close, cancellation, and VoiceOver testing: pending.
- No GitHub Actions workflow or IPA build was triggered.

## Batch 003 — Tab Groups architecture and backward-compatible migration plan

Status: architecture selected and implemented across Batches 004–006.

### Confirmed current architecture
- `BrowserManager.tabs` is the canonical ordered tab collection.
- `SavedSession` currently stores `[SavedTab]` and `activeIndex` under the existing `eyeloader.tabs.session` key.
- `SavedTab` currently stores URL and title only; tab UUIDs are recreated on restore.
- Recently Closed uses the separate `eyeloader.tabs.recentlyClosed` key and stores lightweight URL/title/home/time snapshots, capped at 20.
- Session restore recreates WKWebViews and lazily reloads restored URLs; it does not restore the original live WebKit process, form state, playback state, or full back/forward history.
- `observeSession()` currently saves on tab array, active tab, URL and title changes, and app background transitions.
- `BrowserTab.parentID` represents popup/opener lineage; it must remain separate from group membership.

### Selected architecture
1. Add a `TabGroup` Codable/Identifiable model with stable UUID, name, and explicit display order. Keep the group metadata in the saved session.
2. Add optional `groupID: UUID?` to `BrowserTab`, `SavedTab`, and `RecentlyClosedTab`.
3. Make `BrowserTab.groupID` the sole source of tab membership. Do not store tab ID arrays inside `TabGroup`.
4. Keep `BrowserManager.tabs` as the single canonical tab-order array. Group sections are a presentation over this array; relative order inside each group is retained.
5. Persist groups and tabs together in the existing single session payload/key, so one encoded session represents a consistent snapshot.
6. Keep Recently Closed in its existing separate key; include optional group ID in each new snapshot. When restoring, apply the group only if that group still exists; otherwise restore as Ungrouped.
7. Deleting a group moves its tabs to Ungrouped; it never closes tabs. Empty groups remain until explicitly deleted.
8. New tabs opened by a page/popup inherit the opener's group. Duplicated tabs inherit the source tab's group.
9. Closing a tab records its current group. Restoring it returns it to that group if it still exists.
10. Reordering within a group preserves the existing canonical order. Moving across groups updates membership and places the tab at the requested destination without recreating its WKWebView.
11. Group creation, rename, reorder, collapse-state changes (if persisted), membership changes, and deletion must all trigger session persistence.

### Backward-compatible migration rules
- Do not change either existing UserDefaults key.
- Before the first migration write, keep one byte-for-byte safety copy of the existing session and Recently Closed payloads under separate pre-Tab-Groups backup keys.
- Add only optional Codable fields to the existing saved payloads in the first migration step: `SavedTab.groupID`, `SavedSession.groups`, and `RecentlyClosedTab.groupID`.
- Missing optional fields in pre-Tab-Groups JSON decode as nil; legacy tabs therefore become Ungrouped and legacy Recently Closed entries remain restorable.
- On the first successful save after loading a legacy session, write the extended session format while preserving tab URLs, titles, order, and active index.
- Do not clear or rewrite Recently Closed merely because the new field is absent.
- Validate decoding with fixtures representing the exact old SavedSession and RecentlyClosedTab JSON shapes, plus new-format round trips.
- If a stored tab references a missing group, normalize it to Ungrouped rather than dropping the tab.
- Preserve existing lazy WKWebView restoration behavior and all existing download/session lifecycle behavior.

### Implementation sequence
- Batch 004: add Codable models and optional group membership fields; implement load/save compatibility and normalization. No UI redesign in this batch.
- Batch 005: implement create/rename/delete/reorder group, assign/move tabs, and integrate new/duplicate/close/restore lifecycle behavior.
- Batch 006: render grouped sections in TabSwitcher; add create/manage group actions, collapse/expand, and drag/move interactions. Keep existing select, close, duplicate, Recently Closed, and tab reorder behavior.
- Batch 007: run legacy JSON decode tests, new JSON round-trip tests, missing-group fallback tests, recently-closed restore tests, and reorder/membership logic checks. Run available Swift parsing/type checks.
- Batch 008: only after source review and user approval, perform the combined GitHub Actions IPA build and real-device test pass.

### Required test cases
- Legacy session with multiple tabs and a non-zero active index restores unchanged as Ungrouped.
- Legacy Recently Closed entries still decode and restore.
- New session saves and restores group IDs, group names/order, tab order, and active tab.
- Recently Closed tab restores into its original group if it exists.
- Recently Closed tab falls back to Ungrouped if its former group was deleted.
- Deleting a group preserves all its tabs and their order.
- Popup/new child tab and duplicate tab inherit the intended group.
- Moving/reordering tabs across groups preserves BrowserTab/WKWebView object identity and active tab identity.
- Missing/invalid group references never cause tabs to be discarded.
- Background save and app relaunch preserve the combined session.

## Batch 004 — Persistent group data model and legacy decoding

Status: source changes committed; isolated Codable compatibility checks passed; full project build/type-check and device validation pending.

### Changes
- Added `TabGroup` metadata with stable UUID, name, sort order, and collapsed state.
- Added optional `groupID` to `SavedTab`, `RecentlyClosedTab`, and observable `BrowserTab`.
- Added optional group metadata to `SavedSession`; the existing session and Recently Closed UserDefaults keys are unchanged.
- Added one-time pre-migration byte-for-byte safety copies for the existing session and Recently Closed payloads before either can be rewritten.
- Session save now writes tab membership and ordered group metadata in the same saved-session payload.
- Session restore loads group metadata first and normalizes references to missing groups to Ungrouped.
- Recently Closed snapshots now capture group membership and restore into the matching existing group, or Ungrouped if that group no longer exists.
- Existing session and Recently Closed data are copied once to dedicated backup keys before migration writes, protecting the original payloads if a future decode/restore issue appears.
- Session observation now reacts to group metadata and per-tab group membership changes.
- Existing URL/title/order/active-index/lazy WKWebView restore behavior remains intact.

### Validation
- Verified with an isolated Swift Codable executable:
  - Old SavedSession JSON without group fields decodes; all legacy tabs become Ungrouped.
  - Old RecentlyClosedTab JSON without groupID decodes.
  - New SavedSession round-trip preserves group metadata and tab membership.
- Verified the one-time UserDefaults safety-copy behavior with an isolated Swift executable: the original payload remains byte-for-byte preserved and is not overwritten by a later save.
- This was a focused model-level compatibility test, not a full-project build or full BrowserManager type-check.
- Full Xcode/iOS build: not run.
- Real-device migration test: pending.
- No GitHub Actions workflow or IPA build was triggered.

## Batch 005 — Group operations and tab lifecycle integration

Status: implemented in source; isolated group-operation logic check passed; full project build and device validation pending.

### Changes
- Added create and rename group operations (empty names rejected).
- Added group reordering with normalized persistent sort order.
- Added group deletion that moves its tabs to Ungrouped without closing tabs or changing their relative order.
- Added tab movement between groups and Ungrouped; existing BrowserTab/WKWebView objects are retained.
- New popup/child tabs inherit the opener's group.
- A manually opened new tab inherits the currently active tab's group; startup/Close All fallback tabs remain Ungrouped.
- Duplicated tabs, including a duplicated start page, inherit the source tab's group.
- Recently Closed group restoration and missing-group fallback were added in Batch 004.
- All group and membership mutations are observed by the existing session save pipeline.

### Validation
- Isolated Swift logic check passed for creating groups, moving a tab between groups, deleting a group, preserving the tab as Ungrouped, and retaining tab identity.
- This is a focused logic check, not a full BrowserManager compile or iOS build.
- Full Xcode/iOS build: not run.
- Real-device tests: pending.
- No GitHub Actions workflow or IPA build was triggered.

## Batch 006 — Grouped Tab Switcher UI

Status: implemented in source; visual/device interaction testing pending.

### Changes
- Tab Switcher now renders an Ungrouped section and ordered group sections.
- Group sections show tab counts and support collapse/expand; collapsed state is persisted.
- Added create-group and rename-group editor.
- Added group reordering and confirmed group deletion; deletion moves tabs to Ungrouped.
- Added per-tab context-menu actions to move tabs to any group or Ungrouped.
- Drag/drop reordering is restricted to tabs within the same group; cross-group moves use the explicit Move to Group action.
- Preserved existing tab selection, close, duplicate, Recently Closed, swipe-to-close, VoiceOver reorder actions, and bottom-bar controls.
- Empty groups remain visible and can be managed.

### Validation
- Source review confirms all grouped sections use the existing canonical `BrowserManager.tabs` array; no second tab collection was introduced.
- Source review confirms group collapse, membership, and group order feed the existing session persistence observer.
- When the active tab belongs to a collapsed group, opening the Tab Switcher expands that group before scrolling to the active tab.
- First full-project Xcode build was attempted in GitHub Actions run #38 on 2026-12-20; project generation succeeded, but Swift compilation failed with three source errors. See Batch 008 below.
- The three compile errors were corrected on this branch; a clean rebuild is still pending.
- Real iPhone UI, drag/drop, scrolling, context menu, sheet, confirmation dialog, VoiceOver, and relaunch tests: pending.

## Batch 007 — Static review and validation

Status: source-level review completed; focused isolated checks passed; full-project validation and device checklist remain.

### Review notes
- Confirmed `BrowserManager.tabs` remains the only canonical tab array.
- Confirmed group membership is stored only on `BrowserTab.groupID`; group metadata does not duplicate tab-ID membership lists.
- Confirmed legacy session and Recently Closed payloads remain decodable with missing optional group fields.
- Confirmed pre-migration session and Recently Closed payloads are backed up once under separate keys before migration writes.
- Confirmed active tabs inside collapsed groups are revealed when the Tab Switcher opens.
- Confirmed cross-group drag/drop is blocked; explicit Move to Group action changes membership.
- Reviewed tab creation, popup inheritance, duplicate, close, Recently Closed restore, group deletion, movement, reorder, and session-observation paths across the current branch sources.
- Corrected a data-loss window in Recently Closed restore: the restored tab is now written to the main session before its Recently Closed snapshot is removed. A termination between the two writes can leave a harmless duplicate entry rather than lose the restored tab.
- Rechecked the restore ordering against the existing synchronous JSON/UserDefaults persistence helper; the restored URL/title/group and active index are included in the session snapshot before the Recently Closed list is updated.
- Earlier isolated Codable, group-operation, reorder, and backup-helper checks remain the available executable validation; these do not replace a full-project compile.
- No full-project SwiftUI type-check or Xcode build is available in the current environment.

### Real-device checklist (pending)
- [ ] Install the new IPA over the existing app without deleting the app or its data; verify all previously open tabs and active-tab selection.
- [ ] Verify pre-existing Recently Closed entries remain available.
- [ ] Create, rename, collapse, expand, and reorder groups; force-quit/relaunch and verify persistence.
- [ ] Move tabs between groups and Ungrouped; verify tab pages remain loaded and order is correct.
- [ ] Open a new tab from a grouped active tab, open a popup/child tab, and duplicate a tab; verify group inheritance.
- [ ] Close a grouped tab and restore it from Recently Closed; verify its group is restored.
- [ ] Delete a group; verify its tabs remain open under Ungrouped.
- [ ] Test drag reorder within a group, swipe-to-close, scrolling, context menus, active-tab reveal, and VoiceOver.

## Batch 008 — First GitHub Actions build and compile fixes

- Owner-triggered workflow run #38 used `feat/advanced-tab-management` at commit `919d5dc2f7bd85bc2b954a6f718507570da5de61`.
- XcodeGen project generation succeeded. The unsigned iOS compile then failed with three Swift errors:
  - `BrowserManager.swift:422`: `switchToLatest()` publisher needed type erasure before inclusion in `Publishers.MergeMany`.
  - `TabSwitcherView.swift:28`: the inline ungrouped-tab filter expression exceeded Swift's type-checking limit.
  - `TabSwitcherView.swift:151`: `TabCard` initializer arguments were not in the declared memberwise parameter order.
- Fixes committed on this branch:
  - Erased the switched publisher to `AnyPublisher<Void, Never>`.
  - Extracted ungrouped tabs, ordered groups, and per-group tab filtering into small typed helpers.
  - Reordered `TabCard` initializer arguments to match its declaration.
- Follow-up compile is required. The Swift concurrency warnings in other files were not build-stopping errors in run #38 and were not changed as part of this targeted fix.
- IPA packaging, artifact upload, and GitHub Release steps were skipped because compilation failed.
- No PR merge or Ready-for-review change was made.

## Batch 008 follow-up — Second compile attempt

- Owner-triggered workflow run #39 used the updated branch after the first three targeted fixes.
- XcodeGen generation succeeded. Swift compilation passed the earlier BrowserManager publisher mismatch and TabCard argument-order errors.
- One remaining SwiftUI type-check timeout was reported in `TabSwitcherView.swift:50`, on the nested tab-section view expression.
- Refactored the view into separate `ungroupedSection`, `groupSections`, `groupSection(_:)`, and `tabSections(minHeight:)` helpers to reduce the compiler's expression complexity.
- A further clean build is required. Run #39 did not package or upload an IPA.

## Batch 008 follow-up — Third compile attempt

- Owner-triggered workflow run #40 used the updated `feat/advanced-tab-management` branch; XcodeGen project generation succeeded.
- Swift compilation passed the earlier publisher/type-check/initializer issues but failed at `TabSwitcherView.swift:83:38`: the parent container's `.onDrop(of:)` trailing-closure call was resolved to the `DropDelegate` overload, which does not accept a closure.
- Corrected the call to use the explicit `isTargeted: nil, perform:` overload while preserving its reset-on-drop behavior. Per-card `.onDrop(of:delegate:)` remains unchanged because it intentionally uses `TabCardDropDelegate`.
- The fix is committed on the feature branch. Run #40 did not produce an IPA; packaging and release steps were skipped.
- Swift concurrency diagnostics in HLSDownloader, MediaPlayerView, and UserScripts remain warnings in this run, not the reported build-stopping error. They need a separate Swift-concurrency review before any future Swift 6 language-mode migration; they were not mixed into this narrow API-overload fix.
- A new full build is required to validate the correction. No real-device validation has occurred.

## Batch 009 — Successful full iOS build and IPA packaging

- Owner-triggered GitHub Actions run #41 (run ID 50592976007) used branch `feat/advanced-tab-management` at commit `1806786048118a8ae5ddf3251afe29695aaaa5d3`.
- All workflow steps completed successfully: XcodeGen project generation, unsigned iOS Release build, IPA packaging, release-note preparation, artifact upload, and GitHub Release publication.
- Confirmed artifact: `NovaSurf-unsigned-ipa` (artifact ID 17352104384; 5662380 bytes; SHA-256 `sha256:99759133baeece12eb4d8739cbb00f0f26af7b8d0727fc4cff4ad56059928188`; expires 2027-03-20T06:47:42Z).
- Owner reports the IPA was installed on the iPhone. This confirms build/package/install, not yet feature-level device verification.
- Batch 008's full-build gate is now passed. Remaining work is the real-device regression checklist below; PR #3 remains Draft and unmerged until the owner confirms testing and reviews the result.

### Real-device checklist (owner testing pending)
- [ ] Confirm existing tabs, active tab, and Recently Closed entries survived install-over-existing-app.
- [ ] Create, rename, collapse, expand, and reorder groups; force-quit/relaunch and verify persistence.
- [ ] Move tabs between groups and Ungrouped; verify pages remain loaded and order is correct.
- [ ] Open a new tab from a grouped active tab, open a popup/child tab, and duplicate a tab; verify group inheritance.
- [ ] Close a grouped tab and restore it from Recently Closed; verify its group is restored.
- [ ] Delete a group; verify its tabs remain open under Ungrouped.
- [ ] Test drag reorder within a group, swipe-to-close, scrolling, context menus, active-tab reveal, and VoiceOver.

## Current next task

Complete the Batch 009 real-device regression checklist. Record any failures with exact steps and screenshots/logs before changing source. Do not merge PR #3 or mark it Ready until device verification and owner approval.

## Known validation boundaries

- Full Xcode/iOS build is unavailable in the current Linux environment.
- Real-device verification is still required for drag/drop, grouped scrolling, gestures, VoiceOver, session relaunch, and WKWebView behavior.
- The repository workflow is `workflow_dispatch` only and publishes an unsigned IPA artifact plus a GitHub Release after a successful build. The connected GitHub tools here can inspect runs but do not expose the workflow-dispatch action, so the owner must start the follow-up run from Actions and select `feat/advanced-tab-management`.
- PR #3 remains Draft and unmerged; do not mark Ready or merge without explicit owner approval.

## Deferred

Memory-based WKWebView suspension remains deferred because removing or hiding WKWebViews is not a reliable public suspension mechanism and may disrupt page state.
