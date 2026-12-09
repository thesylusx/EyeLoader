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
- Builds only on tags; batch commits, tag purposefully. M1 build verified OK.

## Design direction (owner's reference screenshots)
- Minego-style dark purple browser + light/dark news browser: wallpaper hero start page, big rounded search bar with purple outline, colorful site-icon shortcut grid with an Add tile, minimal floating bottom nav, History / Bookmarks / Downloads quick buttons.
- Implemented: purple accent + deep dark surfaces, gradient or custom-photo wallpaper, favicon grid, floating bottom pill, quick buttons (Downloads button arrives with M3).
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

## Feature specs (planned)
- M3 Downloads: background URLSession, multi-part ranged download with single-stream fallback, all file types (hook: non-displayable navigation responses), offline library, clipboard link detection.
- M4 Media/Player: detect media during playback -> bottom-sheet downloader; direct MP4 always saved as .mp4 (never converted to .m3u8); custom AVPlayer controls, background audio, Portrait/Landscape toggle button.
- M5 Ad blocker: WKContentRuleList, toggles, custom rules/domains, whitelist. DNS section: only what is technically possible.

## Known technical limits
- WKWebView cannot use an app-level custom DNS. DNS section will offer: DoH for the app's own download requests (where feasible) and a guide for system-wide DoH. No invented features.
- Unsigned IPA: the owner's signing tool must keep the background-audio capability (Info.plist key is enough for audio).

## Rejected approaches
- Signed builds with certificate secrets in GitHub (owner does not want signing setup).
- HTML/web wrapper UI (must be native SwiftUI).
- Building on every commit.
