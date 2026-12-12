# EyeLoader - Project Status

**Current milestone:** v0.3.3 code complete for Priority #1 (Settings hub), #2 (video detection + quality sheet) and #3 (local notifications + live progress strip), plus the bottom-up Tabs view and address bar history / bookmark suggestions. Next: run ONE combined build, then Priority #4. Driven by `docs/MASTER_CHECKLIST.md` (tags + Priority Execution Order live there). v0.3.2 never got its own build either, so the first CI run covers v0.3.1 + v0.3.2 + v0.3.3 code. The last CI attempt failed with a temporary GitHub runner server error BEFORE building, so there is still no compile result at all.

## Completed
- M1 Foundation (v0.1.0)
- M2 Browser Core + reference-design restyle (v0.2.1)
- M3 Download Engine (v0.3.0, owner-tested): clipboard link detection OK, pasted direct link downloads and plays, pause/resume OK, background download OK
- v0.3.1 fixes (code committed, not yet tested on device): page-click downloads (APK etc.) via WebKit downloads; popup-tab parent tracking, back-to-parent, left-edge swipe
- v0.3.2 (code committed, not yet built): unprompted-download + 0-byte junk blocking, live speed / ETA, tab swipe-to-close, app icon pipeline, dispatch-only release workflow, bottom-up layout, Aloha-style menu, userscript manager, Downloads bar icon + fly animation, ~0.32 s motion
- v0.3.3 Priority #1 (code committed, not yet built): Settings hub with General, Start Page, Player & Media, Privacy & Data, Downloads, Userscripts, About pages
- v0.3.3 Priority #2 (code committed, not yet built): in-page video / stream detection, address-bar download button, quality sheet, HLS playlist parser + segment downloader
- v0.3.3 Tabs view bottom-up (code committed, not yet built; only `TabSwitcherView.swift` changed): `...` / tab count / `+` / `Done` moved into a floating bottom bar, cards pinned to the bottom and scrolled to the active tab, swipe-to-close and ~0.32 s motion kept
- v0.3.3 Priority #3 (code committed, not yet built): local download notifications with a Settings > Downloads toggle, and a live strip above the bottom bar (count, percent, speed, time left). New file `Downloads/DownloadActivity.swift`; `DownloadManager.swift` was NOT touched (the notifier only watches `items` status changes). Changed: `EyeLoaderApp.swift` (starts the notifier), `BrowserBottomBar.swift` (strip), `SettingsPages.swift` (section + reset key). Live Activity / Dynamic Island skipped on purpose (widget extension would risk the unsigned build).
- v0.3.3 Address bar suggestions (2026-12-12, code committed, not yet built): while typing in the address bar, matching bookmarks and history pages appear above the field (max 6, bookmarks first, de-duplicated); tap opens the page, the arrow copies the address into the field. New file `Browser/AddressSuggestions.swift` (matching engine + list view); `Browser/AddressBar.swift` reads `HistoryStore` / `BookmarkStore` from the environment (already provided in `EyeLoaderApp`). Stores, `RootView`, clipboard code and project.yml untouched; no new target or entitlement.

## Next (v0.3.3, in priority order - see MASTER_CHECKLIST)
4. Downloads multi-select, resumeData / Retry status (also fix: HLS rows must not Retry through the file engine)

## Pending after that
- Cleaner start page (no center logo block), start-page toggles, tab restore
- M4 Media/Player (custom AVPlayer, background audio, orientation button)
- M5 Ad blocker + DNS section

## Active issues / blockers
- Not compiled locally and no successful CI run yet. Large amount of new code since the last verified build (v0.3.0): if CI shows compile errors, send the first error lines.
- Exact error text from the APK sites was not captured. If APK still fails, get the exact message or a screenshot.
- Page-click downloads are handled by WebKit (not multi-part, cannot pause, die when the app is killed -> shown as failed with Retry).
- HLS downloads run in the foreground only; output is .ts (or .mp4 for fragmented-MP4 streams); separate audio streams are saved as a second file.
- Dark page is a CSS force-dark filter (not site-native dark); Find on page uses the system find bar.
- The live strip adds ~36 pt above the bottom bar while a download runs, so the page area shrinks slightly then (by design, keeps everything in the thumb zone).
- Address suggestions: the list sits in the layout above the field, so the page area shrinks while it is visible (up to about 6 rows); the start page's own search bar has no suggestions yet; the list is built from the saved history (max 500 entries) and bookmarks, and history is empty when "save history" is off.
- PROJECT_MAP.md was not opened in the 2026-12-12 session; it still needs the `AddressSuggestions.swift` entry.

## Device test checklist (v0.3.2 + v0.3.3)
1. Bottom: address bar sits above the bar on web pages; typing hides the bar; Downloads icon, Tabs count, Menu work.
2. Menu: Find, Desktop, Dark page, Bookmark, Bookmarks / History / Downloads sheets, Share, Scripts switch, Settings, Clear Data dialog.
3. Start a real download (APK / direct link): disc flies to the Downloads icon, ring + badge show, speed / ETA in the list; ad / popup tabs must NOT create `0 KB` entries.
4. Settings hub: every section opens; toggles persist; Reset Settings; Privacy clear buttons show a confirmation / done message; Media toggles apply to NEW tabs.
5. Userscripts: Settings > Userscripts > Manage > + > paste a small script and open a matching page; tap a Greasy Fork Install link -> install prompt.
6. Tab overview (bottom-up): the bottom bar shows `...` (Close All Tabs), tab count, `+`, `Done`, all reachable with the thumb; cards sit at the bottom (few tabs) or scroll to the active tab (many tabs); swipe a card right-to-left to close; `+` opens a new tab; transitions feel calm (~0.3 s).
7. Video detection: open a page with a normal MP4 video, press play -> a film button with a count appears beside the address bar; the sheet lists the quality; Download adds a row in Downloads and the file is a playable .mp4.
8. HLS: open a page that plays an .m3u8 stream; the sheet lists one row per quality; download one and check the row in Downloads fills up and ends as a .ts / .mp4 file.
9. Notifications: start a bigger download, iOS asks for notification permission (allow); lock the phone / switch to another app; when it finishes a "Download finished" notification arrives; a failed one shows "Download failed". Settings > Downloads > Notifications switch off -> nothing is posted; if iOS permission was denied the section shows an "Allow Notifications in iOS Settings" button.
10. Live strip: while a download runs a capsule above the bottom bar shows count, percent, speed and time left with a thin progress line; with 2 downloads the numbers are combined; tap opens Downloads; it slides away ~1 s after the last download ends.
11. Address suggestions: bookmark a site and visit another, open a web page, tap the address bar (nothing listed yet, the current address is selected); type a few letters of the bookmarked / visited site -> rows appear above the field (star = bookmark, clock = history, bookmarks first); tap a row -> keyboard closes and the page opens; type again and tap the arrow -> the address lands in the field for editing; typing a word that matches nothing shows no list; pressing Go / Cancel works as before; Settings > Privacy > clear history empties the history rows.

## Exact next step
Run Actions > Build Unsigned IPA > Run workflow (version blank) again (the earlier failure was a GitHub runner server error), install, go through the checklist above and report compile errors (first lines from Actions) or screenshots. Then continue with Priority #4 (Downloads multi-select, resumeData / Retry status).
