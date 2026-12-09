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
- Version comes from the tag (`v0.2.0` -> 0.2.0). Add a `## vX.Y.Z` section to docs/CHANGELOG.md BEFORE tagging.
- Builds only on tags; batch commits, tag purposefully. M1 build verified OK.

## Architecture decisions
- XcodeGen is the single source of project structure; `.xcodeproj` is git-ignored and generated in CI. Info.plist is generated from `project.yml`.
- Theme: `ThemeManager` + dynamic color tokens in `Theme`; `.preferredColorScheme` on root and sheets.
- Browser (M2): one `BrowserTab` (NSObject + ObservableObject) per WKWebView, state mirrored from the web view with KVO. `BrowserManager` owns the tab list. Start page is a SwiftUI overlay shown while `tab.isHome` (web view stays underneath so Home/Back keep the page).
- Persistence: history (cap 500), bookmarks, shortcuts, search engine in UserDefaults as JSON. Tabs are not persisted yet.
- Address input: full URL -> load; bare domain/localhost/IPv4 -> https://; otherwise search with the selected engine.
- target=_blank / window.open -> new tab (WKUIDelegate). Non-web schemes (tel, mailto, app links) are opened by iOS.
- User agent is Safari-like (`applicationNameForUserAgent`) so sites serve normal mobile pages.
- Start page tiles use letter icons (no favicon fetching) to avoid extra network code.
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
