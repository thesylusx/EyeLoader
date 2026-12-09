# EyeLoader - Project Notes

## Goal
Personal-use native SwiftUI iOS app: browser + download engine + custom video player + ad blocker. Not for the App Store.

## Device / constraints
- iPhone 14 Pro Max, iOS 27.2.1. Owner works only from a phone and is not a developer.
- Deployment target iOS 16.0 (SwiftUI limited to iOS 16 APIs; ObservableObject, not @Observable).
- Repo: github.com/thesylusx/EyeLoader

## Unsigned IPA workflow
- `.github/workflows/build-ipa.yml` runs on tags `v*` (and manual `workflow_dispatch`, which only uploads an artifact).
- Steps: checkout -> `brew install xcodegen` -> `xcodegen generate` -> `xcodebuild` Release, `-sdk iphoneos`, `CODE_SIGNING_ALLOWED=NO` -> zip `Payload/EyeLoader.app` into `EyeLoader-vX.Y.Z.ipa` -> GitHub Release with version, build number (= run number) and the CHANGELOG section.
- No .p12 / .mobileprovision / secrets. Owner signs and installs the IPA himself.
- Version comes from the tag. Add a `## vX.Y.Z` section to docs/CHANGELOG.md BEFORE tagging.
- Builds only on tags; batch commits, tag purposefully. M1, v0.2.1 and v0.3.0 builds verified OK.
- Owner wants this changed to workflow_dispatch-only with an optional `version` input and automatic tag + Release (pending, see PROJECT_STATUS).

## Design direction (owner's reference screenshots)
- Minego-style dark purple browser + light/dark news browser: wallpaper hero start page, big rounded search bar with purple outline, colorful site-icon shortcut grid with an Add tile, minimal floating bottom nav, History / Bookmarks / Downloads quick buttons.
- Implemented: purple accent + deep dark surfaces, gradient or custom-photo wallpaper, favicon grid, floating bottom pill, quick buttons (Downloads, History, Bookmarks).
- Deliberately not implemented: live crypto cards, news feed, AI center button, camera/mic search, Services grid (no data source; outside required features). Can be added later on request.

## Architecture decisions
- XcodeGen is the single source of project structure; `.xcodeproj` is git-ignored and generated in CI. Info.plist is generated from `project.yml`.
- Theme: `ThemeManager` + dynamic color tokens in `Theme`; `.preferredColorScheme` on root and sheets.
- Browser: one `BrowserTab` (NSObject + ObservableObject) per WKWebView, state mirrored with KVO. `BrowserManager` owns the tab list. Start page is a SwiftUI overlay shown while `tab.isHome` (web view stays underneath so Home/Back keep the page); the address bar is hidden on the start page, which has its own search field.
- Persistence: history (cap 500), bookmarks, shortcuts, search engine in UserDefaults as JSON; wallpaper as downscaled JPEG in Application Support. Tabs are not persisted yet.
- Address input: full URL -> load; bare domain/localhost/IPv4 -> https://; otherwise search with the selected engine.
- Non-web schemes (tel, mailto, app links) are opened by iOS.
- User agent is Safari-like (`applicationNameForUserAgent`).
- Shortcut icons: Google favicon service (network) with letter fallback; wallpaper picker uses PhotosPicker (no permission prompt).
- No third-party dependencies.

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
- UI: Library sheet has a third tab, Downloads (add-link field, progress rows, pause/resume/retry, tap to preview with Quick Look, context menu Share / Copy Link / Remove / Delete File); toast banner at top; Downloads button on the start page.

## Feature specs (planned)
- M4 Media/Player: detect media during playback -> bottom-sheet downloader (uses the own engine); direct MP4 always saved as .mp4 (never converted to .m3u8); custom AVPlayer controls replacing the Quick Look preview (owner: it feels like a popup), background audio, Portrait/Landscape toggle button.
- M5 Ad blocker: WKContentRuleList, toggles, custom rules/domains, whitelist, popup blocking. DNS section: only what is technically possible.

## Known technical limits
- WKWebView cannot use an app-level custom DNS. DNS section will offer: DoH for the app's own download requests (where feasible) and a guide for system-wide DoH. No invented features.
- Unsigned IPA: the owner's signing tool must keep the background-audio capability (Info.plist key is enough for audio).
- blob: / JavaScript-generated links and sub-frame downloads are not hooked yet; use the paste field or the clipboard prompt. Long-press "Download Link" is not hooked.
- Background downloads on iOS are managed by the system; speed/timing in the background is not guaranteed.

## Rejected approaches
- Signed builds with certificate secrets in GitHub (owner does not want signing setup).
- HTML/web wrapper UI (must be native SwiftUI).
- Building on every commit.
- Cancelling the navigation and re-requesting the URL with our own session for page-click downloads (breaks one-time APK links).
