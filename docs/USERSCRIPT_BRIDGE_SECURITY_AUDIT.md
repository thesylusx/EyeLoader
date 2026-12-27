# NovaSurf — Userscript Bridge Security Audit

Updated: 2026-12-25
Scope: source-level review of `EyeLoader/Library/UserScriptBridge.swift`, `EyeLoader/Library/UserScripts.swift`, and `EyeLoader/Browser/BrowserManager.swift` on current main.
Status: Phase 1 native containment checks and Phase 2 per-userscript isolated-world migration are committed on `security/userscript-bridge-isolation`. Not yet built or device-tested. This remains a candidate fix, not a verified security release.

## Current architecture observed

- `UserScriptCompiler.compile` now creates a distinct named `WKContentWorld` for each userscript UUID.
- The native bridge registers a unique message-handler name for each script, only inside that script's isolated world; page-world JavaScript cannot access those handlers.
- Handler registration is synchronized with script enable/disable/install/delete and removed when a tab closes.
- The wrapper embeds one per-launch `sessionToken` into every userscript and sends it with every native bridge message.
- Native validation checks the token, script UUID, exact handler name, exact isolated content world, live tab registration, script existence, and enabled state.
- `GM_registerMenuCommand` callbacks and cross-tab value broadcasts are evaluated in the corresponding userscript's isolated world.
- `GM_xmlhttpRequest` and `GM_download` enforce the script's `@connect` list when it is non-empty. An empty `@connect` list currently means unrestricted HTTP(S) destinations; do not silently change that compatibility policy.
- The bridge exposes privileged native actions: persistent GM values, XHR, download queue insertion, opening tabs, and native menu commands.
- Userscripts now execute in isolated worlds. To avoid falsely exposing the isolated-world window as the real page `unsafeWindow`, the compatibility parameter is retained but passed as `undefined`. Scripts that require page-world globals through `unsafeWindow` will need a future, explicitly limited compatibility mechanism; this is a known compatibility break and must be tested/documented before release.

## Security findings

### High priority: page-world trust boundary
The userscript and website share the page JavaScript world. A hostile page can interfere with JavaScript globals and APIs used by userscripts. The session token is embedded in page-world injected code and is not a cryptographic identity boundary; page-world code can potentially observe or interfere with calls to the message handler. Therefore the token check alone must not be treated as proof that a message came from the intended userscript.

### Missing native-side source checks
The current bridge handler does not visibly validate all of the following before privileged actions:
- `message.webView` is still one of BrowserManager's live tab WebViews.
- The requesting frame URL matches the script's native-evaluated `@match` / `@include` patterns and does not match `@exclude`.
- `@noframes` scripts cannot issue bridge messages from a subframe.
- The message arrives in the expected content world, rather than merely from a page-world handler.
- The frame URL and WebKit security origin agree.

These checks reduce cross-frame, stale-tab, and scope-confusion risks. Phase 2 additionally removes the privileged handler from the page world; verification is still pending.

## Implementation progress

### Phase 1 — Native containment checks (source change committed; verification pending)

Implemented in `EyeLoader/Library/UserScriptBridge.swift`:

- Reject messages unless the per-script handler name and matching isolated content world are correct.
- Require the originating WebView to still belong to BrowserManager's live tabs.
- Enforce `@noframes`, `@match` / `@include`, and `@exclude` on the native side.
- Compare the frame URL's scheme/host with WebKit's security origin.
- Use the browser-owned frame URL for `@connect` host decisions and download Referer context; ignore the page-supplied `page` field.
- Preserve the existing empty-`@connect` compatibility behavior.

**Important limitation at the end of Phase 1:** this was defense-in-depth only. The Phase 2 change below removes privileged handlers from Page World, but neither phase has been built or device-tested yet.

**Verification required:** build, then test matching/non-matching pages, excluded URLs, main-frame vs iframe behavior, `@noframes`, SPA navigation, redirects, closed tabs, and existing GM APIs.

## Phase 2 — Per-userscript isolated worlds (source change committed; verification pending)

- Every enabled script gets a stable named `WKContentWorld` derived from its existing UUID.
- Each script gets a unique native handler name derived from the same UUID. The native bridge accepts a message only when the handler name, script UUID, registered WebView handler, and `WKScriptMessage.world` all agree.
- Menu-command callbacks and cross-tab value-change broadcasts execute in the owning script's isolated world.
- Handler registrations are added/removed as scripts are enabled, disabled, installed, or deleted, and removed when the tab closes.
- The existing script UUIDs and stored GM values are preserved.
- `unsafeWindow` is deliberately passed as `undefined` rather than incorrectly aliasing it to the isolated world's `window`. This is a known compatibility limitation; no page-world privileged handler or token bridge is added to work around it.

**Verification required:** compile on the project's minimum iOS target and test scripts that do and do not use `unsafeWindow`, plus the complete GM API and hostile page-world bridge attempts.

## Remaining implementation / verification sequence

1. Build the branch and resolve any WebKit API / Swift compiler errors.
2. Test page-world attempts to invoke or enumerate per-script bridge handlers; they must not reach native code.
3. Test same-origin and cross-origin iframe attempts, `@noframes`, native `@match` / `@include` / `@exclude`, redirects, SPA navigation, and stale tabs.
4. Verify GM values, listeners across tabs, XHR, download, open-in-tab, menu commands, `@require`, and run-at timing.
5. Review `@connect` redirect behavior, request headers, download filenames, payload sizes, and cancellation when a tab closes.

## Required regression and security tests

- A page script attempts to call `eyeloaderGM` directly and forge a message for an installed script.
- A same-origin and cross-origin iframe attempts bridge calls; verify `@noframes` and frame matching.
- A script with a narrow `@match` or `@exclude` is tested on matching, non-matching, redirected, and SPA-navigated URLs.
- Disable or remove a script while a page is open; subsequent messages must be rejected.
- Close a tab while an XHR/download/menu command is pending; stale callbacks must not mutate a new tab or closed session.
- Verify `GM_setValue`, `GM_getValue`, `GM_addValueChangeListener`, XHR, download, open-in-tab, and menu commands across tabs.
- Verify `@require`, document-start/body/end timing, and current userscript compatibility on iOS 16+.

## Scope boundary

This audit is not a claim that the current bridge has been exploited. It identifies a trust-boundary weakness from the inspected source. No security fix is considered complete until isolated-world behavior, API compatibility, and hostile-page tests pass. Do not expand privileged GM APIs before this work is addressed.

## Priority

After the download reliability build/device gate and Tab Groups regression, this is the next high-priority security batch. HLS muxing and additional player features remain deferred.