# Profile Scout

Mobile-first userscript foundation for NovaSurf and compatible Safari userscript managers.

## Current scope (0.2.0)

- Detects a username-like first path segment on Instagram, OnlyFans, Fansly and Privacy.com hosts.
- Adds a compact floating panel designed for narrow iPhone screens and safe-area insets.
- Opens a configurable HTTPS search provider using an encoded {query} placeholder.
- Saves recent searches and favorites.
- Scans the current page DOM for image, video and audio URLs already exposed by the page.
- Organizes saved media records into local albums, opens or downloads individual records through GM_download when supported, and exports/imports the library as JSON.
- Watches SPA history changes and updates the detected username.

## Install in NovaSurf

1. Open the raw .user.js file from this repository in NovaSurf.
2. Use NovaSurf's Userscripts install prompt and review the script metadata/permissions.
3. Enable Profile Scout in the Userscripts settings.
4. Open a supported site and tap the floating magnifier button.
5. Enter a username and choose Search profile, or use Scan visible media on a page whose media you are permitted to access.

If opening the raw file does not trigger NovaSurf's installer, use the app's Userscripts screen and its install-from-URL flow with the raw GitHub URL for this file.

## Safari

The script uses common userscript APIs when available and falls back to page-local storage / window.open for basic operation. Safari requires a compatible userscript manager or extension that supports userscript metadata and the declared GM grants. Exact installation steps and API compatibility depend on that manager; this repository does not yet include a separately validated Safari adapter or signed Safari extension.

## Data and privacy

- Data is stored locally using GM_getValue / GM_setValue when provided by the userscript manager; otherwise it falls back to this site's localStorage.
- Search requests are opened through the configured HTTPS provider. The provider receives the search query.
- Media records contain URLs and page/profile metadata. Signed media URLs can expire and may be sensitive; do not export or share the JSON file without reviewing it.
- The scanner only reads URLs exposed by the current document's DOM. It does not defeat login, subscription, paywall, DRM, or other access controls, and does not scrape private APIs.
- Individual downloads are handed to the userscript manager through GM_download when available. This release does not provide its own queue controls, pause/resume, ZIP archives, or hidden-media fetching.

## Limitations / known gaps

This is an initial usable foundation, not the complete Profile Scout specification. Search-provider presets/multiple providers, robust platform-specific route parsing, full favorite/history management UI, album browsing/filtering, duplicate-content detection, managed download queue/pause/resume, ZIP export, extensive tests, and real-device verification remain outstanding. Privacy.com host matching is provisional and needs confirmation against the intended Privacy product/site.

## Development

- Keep shared logic in this userscript until a tested build pipeline exists.
- Do not add remote @require dependencies.
- Do not change NovaSurf's existing Swift bridge as part of this userscript-only phase.
- Do not claim iPhone/Safari verification without a real device test.
