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
- Builds only on tags; batch commits, tag purposefully. M1 and v0.2.1 builds verified OK.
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
- target=_blank / window.open -> new tab (WKUIDelegate). Non-web schemes (tel, mailto, app links) are opened by iOS.
- User agent is Safari-like (`applicationNameForUserAgent`).
- Shortcut icons: Google favicon service (network) with letter fallback; wallpaper picker uses PhotosPicker (no permission prompt).
- No third-party dependencies.

## M3 Download engine (implemented)
- `DownloadManager.shared` (singleton, ObservableObject) owns everything; AppDelegate touches it at launch and stores the background-session completion handler.
- One background `URLSession` (id `com.eyeloader.app.downloads`, delegate queue = background). All mutable state is main-thread only; delegate callbacks move/validate files, then hop to main.
- Flow: enqueue -> probe (`GET` with `Range: bytes=0-0`, cancelled once headers arrive) -> plan parts -> one `URLSessionDownloadTask` per part (task description `<itemID>#<partIndex>`) -> each part verified -> merge -> Documents/Downloads.
- Parts: ranged + size >= 2 MB -> 2 parts (4 parts from 16 MB); otherwise one plain stream. Server answers 200 to a Range request -> automatic fallback to single stream. Requests send `Accept-Encoding: identity` so byte counts are comparable.
- Strict integrity: each part must equal its expected length, merged size must equal the known total, HTTP status must be 206 (ranged) or 2xx. Mismatch -> up to 3 retries per part (1.5 s steps), then item fails; a failed merge discards the parts so Retry re-downloads cleanly.
- Max 3 items active at once; the rest wait in `queued` (oldest first).
- Pause cancels tasks with resume data (stored as `part-N.resume`); resume/retry reuses it, falls back to a fresh request if the data is stale.
- Headers: Referer, User-Agent (from the web view) and a Cookie header built from the web view's cookie store are saved per item so login-protected downloads work.
- Naming: server/suggested name, else URL name; extension added from MIME type when missing; sanitized; unique names `name (1).ext`. No format conversion (MP4 stays MP4).
- Storage: item list in `Application Support/EyeLoaderDownloads/items.json`, part files in a folder per item, finished files in `Documents/Downloads` (Files app shows it because `UIFileSharingEnabled` is on). Only file names are stored, never absolute paths (container path changes after re-signing/reinstall).
- Startup / recovery order: load list -> fix impossible states (`probing` -> `queued`, `completed` with missing file -> `failed`) -> create background session -> `getAllTasks` reconcile (keep tasks that match an unfinished part of a `downloading` item, cancel the rest) -> after 1 s restart unfinished parts without a task, re-run an interrupted merge, then start queued items. Part files arrive under a unique temp name and are renamed on main, so a duplicate delivery cannot corrupt a finished part. Done parts whose file is missing are reset before merging.
- Web hook: main-frame navigation responses with `Content-Disposition: attachment` or `canShowMIMEType == false` are cancelled in the page and handed to the engine.
- Clipboard detection: on app activation, only when the pasteboard changed; offers http(s) links with a known file extension (video/audio/archive/doc/image/apk/ipa...). `.m3u8` is excluded until M4. Reading the pasteboard may trigger iOS's "Allow Paste" prompt; can be disabled in Settings > Downloads.
- UI: Library sheet has a third tab, Downloads (add-link field, progress rows, pause/resume/retry, tap to preview with Quick Look, context menu Share / Copy Link / Remove / Delete File); toast banner at top; Downloads button on the start page.

## Feature specs (planned)
- M4 Media/Player: detect media during playback -> bottom-sheet downloader (uses the M3 engine); direct MP4 always saved as .mp4 (never converted to .m3u8); custom AVPlayer controls, background audio, Portrait/Landscape toggle button.
- M5 Ad blocker: WKContentRuleList, toggles, custom rules/domains, whitelist. DNS section: only what is technically possible.

## Known technical limits
- WKWebView cannot use an app-level custom DNS. DNS section will offer: DoH for the app's own download requests (where feasible) and a guide for system-wide DoH. No invented features.
- Unsigned IPA: the owner's signing tool must keep the background-audio capability (Info.plist key is enough for audio).
- Downloads: links that need a JavaScript-generated or blob: URL are not captured yet (M4 media detection will cover video). Sub-frame downloads and long-press "Download Link" are not hooked; use the paste field or the clipboard prompt for those.
- Background downloads on iOS are managed by the system; speed/timing in the background is not guaranteed.

## Rejected approaches
- Signed builds with certificate secrets in GitHub (owner does not want signing setup).
- HTML/web wrapper UI (must be native SwiftUI).
- Building on every commit.
