# EyeLoader - Project Status

**Current milestone:** M3 Download Engine + browser polish - v0.3.2 code complete (both batches pushed), awaiting the first CI build and device test

## Completed
- M1 Foundation (v0.1.0)
- M2 Browser Core + reference-design restyle (v0.2.1)
- M3 Download Engine (v0.3.0, owner-tested): clipboard link detection OK, pasted direct link downloads and plays, pause/resume OK, background download OK
- v0.3.1 fixes (code committed, not yet tested on device): page-click downloads (APK etc.) via WebKit downloads; popup-tab parent tracking, back-to-parent, left-edge swipe
- v0.3.2 batch 1/2 (commit 76fed42): unprompted-download + 0-byte junk blocking, live speed / ETA, tab swipe-to-close, app icon pipeline, dispatch-only release workflow, `Motion` timings
- v0.3.2 batch 2/2: bottom-up layout (address bar above the bottom bar), Aloha-style menu (find, desktop, dark page, bookmark, library tiles, share, scripts switch, settings, clear data), richer Settings, userscript manager + `.user.js` install prompt, Downloads bottom-bar icon with progress ring / badge, fly-to-downloads animation, calmer ~0.32 s motion everywhere
- Owner-requested items now done: dispatch-only workflow with optional `version`, userscript option

## Pending
- Run the workflow (Actions > Build Unsigned IPA > Run workflow, version blank) and install; test v0.3.2 + v0.3.1 on device (checklist below)
- Owner-requested, NOT yet implemented: cleaner start page (no center logo block, closer to the clean white reference, dual-theme stays expandable)
- M4 Media/Player (in-playback detection + bottom sheet, direct MP4 stays .mp4, AVPlayer, background audio, orientation button). Owner note: current video playback (Quick Look preview) feels like a popup; the proper custom player comes in M4.
- M5 Ad blocker + DNS section

## Active issues / blockers
- Not compiled locally. New in v0.3.2 (2/2): `BrowserMenuSheet`, `DownloadFlight`, `BrowserSettings`, `UserScripts`, `UserScriptsView`; rewritten: `BrowserTab`, `BrowserManager` (now takes `userScripts:`), `BrowserBottomBar`, `AddressBar`, `BrowserContentView`, `RootView`, `SettingsView`, `EyeLoaderApp`, `LibraryView`, `ThemeSwitcher`, `TabSwitcherView`, `Motion`. If CI shows compile errors, send the first error lines.
- Exact error text from the APK sites was not captured. If APK still fails, get the exact message or a screenshot.
- Page-click downloads are handled by WebKit (not multi-part, cannot pause, die when the app is killed -> shown as failed with Retry).
- Dark page is a CSS force-dark filter (not site-native dark); Find on page uses the system find bar.

## Device test checklist (v0.3.2)
1. Bottom: address bar sits above the bar on web pages; typing hides the bar; Downloads icon, Tabs count, Menu (⋯) work.
2. Menu: Find, Desktop (page reloads as desktop), Dark page, Bookmark, Bookmarks / History / Downloads sheets open after the menu closes, Share, Scripts switch, Settings, Clear Data dialog.
3. Start a real download (APK / direct link): disc flies to the Downloads icon, ring + badge show, speed / ETA in the list; ad / popup tabs must NOT create `0 KB` entries.
4. Settings: toggles persist; Userscripts > + > paste a small script (e.g. one using GM_addStyle) and open a matching page; tap a Greasy Fork Install link -> install prompt.
5. Tab overview: swipe a card right-to-left to close; transitions feel calm (~0.3 s).

## Exact next step
Run the build workflow, install, go through the checklist above and report what fails (compile error lines from Actions, or screenshots from the device). After that: cleaner start page, then M4.
