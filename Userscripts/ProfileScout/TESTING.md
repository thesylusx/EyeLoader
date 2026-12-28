# Profile Scout — Test Plan

Status: JavaScript parse check and source-level metadata/safety checks passed in the development tool. No Xcode build, Safari device test, or NovaSurf iPhone test is claimed by this commit.

## Static checks

- [x] Userscript metadata reviewed; version matches the UI.
- [x] JavaScript syntax parse check passes (development-tool parser; not a target-browser runtime test).
- [x] No remote @require dependency is present.
- [x] User-controlled text is inserted with textContent / DOM nodes, not HTML interpolation.
- [ ] Search provider accepts HTTPS only and requires the {query} token.

## Platform / route checks

- [ ] Instagram profile route, post route, reel route, explore and login routes.
- [ ] OnlyFans profile route and reserved application routes.
- [ ] Fansly profile route and reserved application routes.
- [ ] Privacy.com route mapping is confirmed with the product owner.
- [ ] SPA pushState, replaceState and popstate update username correctly.
- [ ] A non-profile route does not invent a username.

## Data / UI checks

- [ ] iPhone narrow viewport, portrait, safe-area inset and keyboard visibility.
- [ ] Panel opens/closes and does not block primary page controls.
- [ ] Search query encoding, provider validation and search history persistence.
- [ ] Favorite add/remove and persistence across reloads.
- [ ] Image/video/audio URL scan and duplicate URL suppression.
- [ ] Album creation and media reassignment.
- [ ] JSON export contains expected records and can be parsed.
- [ ] JSON import validates arrays, merges duplicates safely and preserves existing data.
- [ ] Individual GM_download succeeds/fails with manager callbacks and safe filenames.
- [ ] Storage unavailable/quota error degrades without crashing the page.

## Security / compatibility checks

- [ ] Confirm the userscript manager's GM API semantics and grant handling.
- [ ] Verify no page content is executed as code or inserted as HTML.
- [ ] Verify media URLs are only collected from the current page DOM.
- [ ] Confirm no login/paywall/access-control bypass behavior.
- [ ] Test navigation and cleanup when a page is unloaded.
- [ ] Review behavior when the host page replaces history methods or uses unusual SPA navigation.

## Release gates

Do not label the release complete until the static checks pass, all supported routes are verified, and the exact NovaSurf/Safari manager combinations are tested on physical iPhone devices. Downloads, ZIP export, media import, robust provider management, and the separately built Safari adapter are not part of 0.2.0.
