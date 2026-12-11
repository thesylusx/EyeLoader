# EyeLoader - Project Status

**Current milestone:** v0.3.3 work in progress, driven by `docs/MASTER_CHECKLIST.md` (tags + Priority Execution Order live there). v0.3.2 is code complete and still awaiting its first CI build + device test.

## Completed
- M1 Foundation (v0.1.0)
- M2 Browser Core + reference-design restyle (v0.2.1)
- M3 Download Engine (v0.3.0, owner-tested): clipboard link detection OK, pasted direct link downloads and plays, pause/resume OK, background download OK
- v0.3.1 fixes (code committed, not yet tested on device): page-click downloads (APK etc.) via WebKit downloads; popup-tab parent tracking, back-to-parent, left-edge swipe
- v0.3.2 batch 1/2 (commit 76fed42): unprompted-download + 0-byte junk blocking, live speed / ETA, tab swipe-to-close, app icon pipeline, dispatch-only release workflow, `Motion` timings
- v0.3.2 batch 2/2: bottom-up layout, Aloha-style menu, richer Settings, userscript manager + `.user.js` install prompt, Downloads bottom-bar icon with progress ring / badge, fly-to-downloads animation, calmer ~0.32 s motion

## In progress (v0.3.3, in priority order - see MASTER_CHECKLIST)
1. Settings hub + section pages (General, Start Page, Player / Media, Privacy & Data, Downloads, Userscripts, About)
2. Video detection + quality selection bottom sheet
3. Local notifications (+ Live Activity feasibility)
4. Downloads multi-select, resumeData / Retry status

## Pending after that
- Cleaner start page (no center logo block), start-page toggles, tab restore
- M4 Media/Player (custom AVPlayer, background audio, orientation button)
- M5 Ad blocker + DNS section

## Active issues / blockers
- Not compiled locally. If CI shows compile errors, send the first error lines.
- Exact error text from the APK sites was not captured. If APK still fails, get the exact message or a screenshot.
- Page-click downloads are handled by WebKit (not multi-part, cannot pause, die when the app is killed -> shown as failed with Retry).
- Dark page is a CSS force-dark filter (not site-native dark); Find on page uses the system find bar.

## Device test checklist (v0.3.2)
1. Bottom: address bar sits above the bar on web pages; typing hides the bar; Downloads icon, Tabs count, Menu work.
2. Menu: Find, Desktop, Dark page, Bookmark, Bookmarks / History / Downloads sheets, Share, Scripts switch, Settings, Clear Data dialog.
3. Start a real download (APK / direct link): disc flies to the Downloads icon, ring + badge show, speed / ETA in the list; ad / popup tabs must NOT create `0 KB` entries.
4. Settings: toggles persist; Userscripts > + > paste a small script and open a matching page; tap a Greasy Fork Install link -> install prompt.
5. Tab overview: swipe a card right-to-left to close; transitions feel calm (~0.3 s).

## Exact next step
Finish the Settings hub (item 1), then video detection (item 2). Run the build workflow only after a batch is done, install, report compile errors / device results.
