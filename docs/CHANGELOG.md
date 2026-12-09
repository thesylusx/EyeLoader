# EyeLoader Changelog

Format: `## vX.Y.Z - date`, then Added / Fixed / Known limitations.
The release workflow copies the matching section into the GitHub Release notes.

## v0.1.0 - 2026-12-09

### Added
- Project foundation: XcodeGen `project.yml`, unsigned IPA workflow (release tags `v*`).
- SwiftUI app shell with top bar.
- Theme system: Light / Dark / System, one-tap switcher on the top bar (tap = cycle, long-press = bottom sheet), also in Settings.
- Settings screen (Appearance, About).
- Background audio mode declared in Info.plist (used from M4).

### Verified
- Tag build succeeded, IPA signed manually and installed on iPhone 14 Pro Max; theme switcher and Settings work.

### Known limitations
- No browser, downloads, player or ad blocker yet (M2-M5).
