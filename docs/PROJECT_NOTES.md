# EyeLoader - Project Notes

## Goal
Personal-use native SwiftUI iOS app: browser + download engine + custom video player + ad blocker. Not for the App Store.

## Device / constraints
- iPhone 14 Pro Max, iOS 27.2.1. Owner works only from a phone and is not a developer.
- Deployment target iOS 16.0 (SwiftUI limited to iOS 16 APIs; ObservableObject, not @Observable).
- Repo: github.com/thesylusx/EyeLoader

## Unsigned IPA workflow
- `.github/workflows/build-ipa.yml` runs ONLY by hand: GitHub > Actions > Build Unsigned IPA > Run workflow (`workflow_dispatch`).
- Optional input `version` (e.g. `v0.3.2`). Blank = automatic tag `v<top CHANGELOG version>-r<run number>`. The workflow creates the tag and the GitHub Release (CHANGELOG section as notes) with the unsigned IPA attached; also uploads it as an artifact.
- Steps: checkout -> resolve version -> prepare app icon (`AppIcon/icon.png` -> 1024 px opaque PNG in `Assets.xcassets/AppIcon.appiconset`, skipped when missing) -> `brew install xcodegen` -> `xcodegen generate` -> `xcodebuild` Release, `-sdk iphoneos`, `CODE_SIGNING_ALLOWED=NO`, MARKETING_VERSION / CURRENT_PROJECT_VERSION from the version / run number -> zip `Payload/EyeLoader.app` into `EyeLoader-<tag>.ipa`.
- No .p12 / .mobileprovision / secrets. Owner signs and installs the IPA himself.
- Add a `## vX.Y.Z` section at the TOP of docs/CHANGELOG.md before running it (the base version and release notes come from there).
- Batch commits, run purposefully. M1, v0.2.1 and v0.3.0 builds verified OK.

## Design direction (owner's reference screenshots)
- Minego-style dark purple browser + light/dark news browser: wallpaper hero start page, big rounded search bar with purple outline, colorful site-icon shortcut grid with an Add tile, minimal floating bottom nav, History / Bookmarks / Downloads quick buttons.
- Implemented: purple accent + deep dark surfaces, gradient or custom-photo wallpaper, favicon grid, floating bottom pill, quick buttons (Downloads, History, Bookmarks).
- Deliberately not implemented: live crypto cards, news feed, AI center button, camera/mic search, Services grid (no data source; outside required features). Can be added later on request.

## Architecture decisions
- XcodeGen is the single source of project structure; `.xcodeproj` is git-ignored and generated in CI. Info.plist is generated from `project.yml`.
- Theme: `ThemeManager` + dynamic color tokens in `Theme`; `.preferredColorScheme` on root and sheets.
- Browser: one `BrowserTab` (NSObject + ObservableObject) per WKWebView, state mirrored with KVO. `BrowserManager` owns the tab list. Start page is a SwiftUI overlay shown while `tab.isHome` (web view stays underneath so Home/Back keep the page); on the start page the bottom bar is the only bottom chrome and the hero has its own search field.
- Persistence: history (cap 500), bookmarks, shortcuts, userscripts, search engine in UserDefaults as JSON; wallpaper as downscaled JPEG in Application Support. Tabs are not persisted yet.
- Address input: full URL -> load; bare domain/localhost/IPv4 -> https://; otherwise search with the selected engine.
- Non-web schemes (tel, mailto, app links) are opened by iOS.
- User agent is Safari-like (`applicationNameForUserAgent`).
- Shortcut icons: Google favicon service (network) with letter fallback; wallpaper picker uses PhotosPicker (no permission prompt).
- No third-party dependencies.

## Bottom-up layout + browser menu (v0.3.2)
- `BrowserScreen` (RootView.swift) stacks, top to bottom: web content, `AddressBar` (only when not on the start page), `BrowserBottomBar`. Nothing sits at the top of web pages any more. While the address field has focus (`isEditing` binding) the bottom bar is hidden so the field sits on the keyboard.
- Bottom bar: Back, Forward, Home, Downloads, Tabs (count), Menu. The menu sheet (`BrowserMenuSheet`, detents medium/large) is a 4-column tile grid. Tiles that open another sheet / the find bar call back into RootView, which closes the menu first and runs the action 0.45 s later (two sheets cannot swap instantly).
- Find on page: `WKWebView.isFindInteractionEnabled` + `findInteraction.presentFindNavigator` (native system find bar, iOS 16+).
- Desktop site: `BrowserTab.desktopMode` is applied per navigation through the `decidePolicyFor navigationAction ... preferences` delegate variant (`preferredContentMode`), then the page is reloaded. Default for new tabs: Settings > Browser.
- Dark page: `BrowserTab.forceDark` injects a CSS filter (`invert + hue-rotate`, media re-inverted) as a document-start user script and live via `evaluateJavaScript`. Independent of the app's Light / Dark theme.
- Clear Data: history and/or `WKWebsiteDataStore.default()` (cookies, cache, local storage). Bookmarks and downloaded files are kept.

## Userscripts (v0.3.2)
- `UserScript` (name, code, enabled, sourceURL) in `UserScriptStore` (UserDefaults JSON) + master switch. `UserScriptCompiler` turns each enabled script into a `WKUserScript` (main frame only; document-end, or document-start with `@run-at document-start`).
- Wrapper: URL filter from @match / @include (glob -> regex; `*://*.site.com/*` also matches `site.com`; `/regex/` includes allowed) and @exclude / @exclude-match, a few helpers (GM_addStyle, GM_getValue / GM_setValue / GM_deleteValue stored in the page's localStorage per site, GM_log, unsafeWindow), and try / catch around the code. No @match = all pages.
- Not provided: GM_xmlhttpRequest and other GM_ APIs, @require, @resource, @grant sandboxing, frames.
- `BrowserManager` subscribes to the store (CombineLatest of scripts + enabled) and calls `BrowserTab.setUserScripts` on every tab; new tabs get the current set. Scripts apply from the next page load.
- Installing: paste / edit in Settings > Userscripts, import from a link (`URLSession`), or tap a link whose path ends in `.user.js` (`navigationType == .linkActivated`) -> navigation cancelled -> install alert in RootView.

## Popup / spawned tabs (v0.3.1)
- target=_blank / window.open creates a new tab (WKUIDelegate returns nil, new tab loads the request) and records `parentID` = opener tab.
- Back on a spawned tab: normal web history first; with no history left (or on a blank start page) Back closes the tab and selects the parent. Back is always enabled on spawned tabs.
- Left-edge swipe: a 24 pt strip (only on spawned tabs without page history) closes the tab on a right swipe; with history the web view's own swipe-back handles it.
- `closeTab` selects the parent when the closed tab was active and the parent still exists, otherwise the neighbouring tab.
- A spawned tab that never showed a page and turned into a download (ad redirect -> APK) closes itself.
- Limit: popups are not real child web views (opener relationship / window.opener is lost) and there is no popup blocker yet (M5 ad blocker scope).

## M3 Download engine (implemented)
- `DownloadManager.shared` (singleton, ObservableObject) owns everything; AppDelegate touches it at launch and stores the background-session completion handler.
- Two paths:
  1. Own engine (URL known: pasted link, clipboard link, Retry): one background `URLSession` (id `com.eyeloader.app.downloads`), probe, multi-part, merge. Described below.
  2. WebKit downloads (page clicks, v0.3.1): navigation action/response policy `.download` -> `WKDownload`, handled by `WebDownloadHandler`. Reason: APK sites (Rexdl, LiteAPK) use one-time / expiring / cookie-bound links, and the probe + re-request from our own session fails or burns the link. WebKit continues the same request with the page's cookies, referer and POST body. File streams into `tmp/EyeLoaderWeb/<id>/`, size is checked against Content-Length (skipped when Content-Encoding is present), then moved to Documents/Downloads. Not multi-part, no pause (Pause = cancel, then Retry goes through the own engine), not recovered after app kill (shown as failed with Retry). The handler keeps a strong reference to the web view so closing a popup tab does not cancel the download.
- `DownloadItem.isWeb` is optional so v0.3.0 `items.json` files still decode.
- Own engine flow: enqueue -> probe (`GET` with `Range: bytes=0-0`, cancelled once headers arrive) -> plan parts -> one `URLSessionDownloadTask` per part (task description `<itemID>#<partIndex>`) -> each part verified -> merge -> Documents/Downloads.
- Parts: ranged + size >= 2 MB -> 2 parts (4 parts from 16 MB); otherwise one plain stream. Server answers 200 to a Range request -> automatic fallback to single stream. Requests send `Accept-Encoding: identity` so byte counts are comparable.
- Strict integrity: each part must equal its expected length, merged size must equal the known total, HTTP status must be 206 (ranged) or 2xx. Mismatch -> up to 3 retries per part (1.5 s steps), then item fails; a failed merge discards the parts so Retry re-downloads cleanly.
- Max 3 items active at once; the rest wait in `queued` (oldest first).
- Pause cancels tasks with resume data (stored as `part-N.resume`); resume/retry reuses it, falls back to a fresh request if the data is stale.
- Headers for the own engine: Referer, User-Agent and a Cookie header can be saved per item.
- Naming: server/suggested name, else URL name; extension added from MIME type when missing; sanitized; unique names `name (1).ext`. No format conversion (MP4 stays MP4).
- Storage: item list in `Application Support/EyeLoaderDownloads/items.json`, part files in a folder per item, finished files in `Documents/Downloads` (Files app shows it because `UIFileSharingEnabled` is on). Only file names are stored, never absolute paths.
- Startup / recovery order: load list -> fix impossible states (`probing` -> `queued`, `completed` with missing file -> `failed`, unfinished web downloads -> `failed`) -> create background session -> `getAllTasks` reconcile -> after 1 s restart unfinished parts without a task, re-run an interrupted merge, then start queued items. Part files arrive under a unique temp name and are renamed on main, so a duplicate delivery cannot corrupt a finished part.
- Clipboard detection: on app activation, only when the pasteboard changed; offers http(s) links with a known file extension. `.m3u8` is excluded until M4. May trigger iOS's "Allow Paste" prompt; toggle in Settings > Downloads. Verified working on device with a fdown.net HD link.
- UI: Library sheet has a third tab, Downloads (add-link field, progress rows with live speed + time left, pause/resume/retry, tap to preview with Quick Look, context menu Share / Copy Link / Remove / Delete File); toast banner at top; Downloads button on the start page.

## Unprompted downloads + junk (v0.3.2)
- `UserGestureClock` records the last real finger tap on a web view (with its screen position) or typed / loaded address. A page download (`.download` policy for `<a download>` actions, attachment / non-displayable responses) is accepted only within 45 s of that; otherwise it is cancelled with a "Blocked an automatic download" toast, and a spawned popup tab that never showed a page closes itself. Settings > Downloads > "Block automatic downloads" switches the guard off.
- Empty responses (`expectedContentLength == 0`), downloads that finish with 0 bytes and downloads that fail before any data are removed from the list (`WebDownloadHandler`), so no `0 KB` rows remain.

## Fly-to-downloads animation (v0.3.2)
- `DownloadsBarButton` publishes its bounds through `DownloadIconAnchorKey`; `RootView` reads it with `overlayPreferenceValue` and draws `DownloadFlightLayer` above everything (hit-testing off).
- `DownloadFlightCoordinator.sync` compares the item ids with those already known; for new ids it waits 0.35 s and launches only if one of them still exists (junk is removed within that time). Start point = last tap (screen coordinates from `UserGestureClock`, if within 8 s), else the screen middle. After `Motion.flightDuration` (0.55 s) `arrivals` increments and the icon bumps. Items present at launch are primed so they never fly.
- Icon states: idle = `arrow.down.circle`; active = ring (combined progress of running items with known size) + arrow + count badge (running + queued).

## Motion (v0.3.2)
- All timings come from `Theme/Motion.swift`: `standard` = ease in/out 0.32 s (content swaps, tab switch cross-fade, bars, toast, progress), `spring` (response 0.42, damping 0.86) for snap-backs and bumps, `slow` 0.4 s, `standardDuration` for delays that must match, `flightDuration` 0.55 s for the download flight.
- Tab overview: swipe right-to-left on a card (horizontal drags only, threshold 90 pt) slides it out in `standard` time, then removes it; shorter drags spring back.

## Feature specs (planned)
- M4 Media/Player: detect media during playback -> bottom-sheet downloader (uses the own engine); direct MP4 always saved as .mp4 (never converted to .m3u8); custom AVPlayer controls replacing the Quick Look preview (owner: it feels like a popup), background audio, Portrait/Landscape toggle button.
- M5 Ad blocker: WKContentRuleList, toggles, custom rules/domains, whitelist, popup blocking. DNS section: only what is technically possible.

## Known technical limits
- WKWebView cannot use an app-level custom DNS. DNS section will offer: DoH for the app's own download requests (where feasible) and a guide for system-wide DoH. No invented features.
- Unsigned IPA: the owner's signing tool must keep the background-audio capability (Info.plist key is enough for audio).
- blob: / JavaScript-generated links and sub-frame downloads are not hooked yet; use the paste field or the clipboard prompt. Long-press "Download Link" is not hooked.
- Background downloads on iOS are managed by the system; speed/timing in the background is not guaranteed.
- Userscripts cannot offer GM_xmlhttpRequest (cross-origin requests from a page script are not possible without a native bridge); a message-handler bridge would be needed if it is ever required.

## Rejected approaches
- Signed builds with certificate secrets in GitHub (owner does not want signing setup).
- HTML/web wrapper UI (must be native SwiftUI).
- Building on every commit.
- Cancelling the navigation and re-requesting the URL with our own session for page-click downloads (breaks one-time APK links).


## Current development control (2026-12-20)
- Authoritative plan: DEVELOPMENT_ROADMAP.md; chronological batch record: WORK_LOG.md. Keep PROJECT_STATUS.md, MASTER_CHECKLIST.md, PROJECT_MAP.md, and CHANGELOG.md synchronized with every coherent batch.
- Owner's installed build is NovaSurf 0.3.3 (36). A real-device page-triggered 900.36 MB .m4v test failed on Airplane Mode interruption: WebKit reported a lost network connection and Retry restarted from the beginning. This is the top-priority defect.
- Page-click WKDownload, normal background URLSession/multipart downloads, and HLS downloads are separate paths. A fix in one path does not fix the others.
- WebKit resume data is stored separately from items.json; the originating WKWebView is retained only in-process and bounded to three resumable entries. Relaunch resume is not promised. If WebKit supplies no resume data, a fresh URLSession retry may not preserve one-time URLs, cookies, referer, or POST semantics.
- The CI workflow remains manual (workflow_dispatch) and publishes a tag/release. Do not run it as a side effect of code edits. Syntax parsing is not an Xcode build; device-only behavior remains pending until tested on the owner's iPhone.

## 2026-12-25 — Branch and documentation rule

- All project status, roadmap, work log, changelog, feature inventory, remaining-work, AI workflow and branch-integration records must exist on `main`, even while implementation code is on feature branches.
- Do not merge branches solely because code was committed. Reconcile against current main, review changed files, build the exact merge candidate and complete the required iPhone regression.
- Keep Player/HLS work behind download reliability, tab-management regression, browser stability and userscript security unless a critical playback defect blocks normal use.
- The current branch/PR registry is `BRANCH_INTEGRATION_TRACKER.md`.

## 2026-12-26 — Current continuation state

- Current main head is `534f452534003d11dd4bbe8585aca4140557e0e8` plus the documentation-only commits in this checkpoint.
- PR #6 (`integration/download-stability`) is the active download reliability candidate: 3 ahead / 0 behind, three source files changed, no build/device test yet.
- PR #3 Tab Groups: successful Actions run #41 and owner installation are recorded; grouped-tab regression remains pending.
- `feat/browser-gestures` is 164 ahead / 33 behind main and is not to be merged directly.
- Claude is unavailable; Player-only work and HLS muxing are paused. Do not trigger Actions or merge without owner approval.


## 2026-12-26 — PR #6 replaces stale PR #4

- Active download candidate: `integration/download-stability`, Draft PR #6, 3 ahead / 0 behind main, exactly three source files, mergeable=true.
- PR #4 closed without merging because it contained stale docs and diverged from main. PR #2 is also closed as superseded.
- No build, Actions, or device test has run. Preserve the three source changes but do not merge until verification passes.


## 2026-12-26 — Final clean-branch preparation

Main documentation is being finalized before creating the next source-only integration candidate. The candidate branch will be created from the resulting main HEAD and will contain only the three reviewed download source files. No build or device test has been run.