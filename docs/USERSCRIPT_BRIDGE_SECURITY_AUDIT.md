# NovaSurf — Userscript Bridge Security Audit

Updated: 2026-12-25
Scope: source-level review of `EyeLoader/Library/UserScriptBridge.swift`, `EyeLoader/Library/UserScripts.swift`, and `EyeLoader/Browser/BrowserManager.swift` on current main.
Status: Phase 1 native containment checks implemented on `security/userscript-bridge-isolation` (commit `b8faa72`). Not yet built or device-tested. Phase 2 isolated-world migration remains pending.

## Current architecture observed

- `UserScriptCompiler.compile` creates enabled `WKUserScript` instances without specifying a `WKContentWorld`, so they use the page world.
- `UserScriptBridge.attach(to:)` registers `eyeloaderGM` in `WKContentWorld.page`.
- The wrapper embeds one per-launch `sessionToken` into every userscript and sends it with every native bridge message.
- Native validation checks the token, a parseable script UUID, script existence, and the script's enabled flag.
- `GM_xmlhttpRequest` and `GM_download` enforce the script's `@connect` list when it is non-empty. An empty `@connect` list currently means unrestricted HTTP(S) destinations; do not silently change that compatibility policy.
- The bridge exposes privileged native actions: persistent GM values, XHR, download queue insertion, opening tabs, and native menu commands.
- `unsafeWindow` is currently passed as the page world's `window`, so userscripts execute in the same JavaScript world as the page.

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

These checks are defense-in-depth. They reduce cross-frame, stale-tab, and scope-confusion risks, but they do not by themselves solve page-world tampering.

## Implementation progress

### Phase 1 — Native containment checks (source change committed; verification pending)

Implemented in `EyeLoader/Library/UserScriptBridge.swift`:

- Reject messages unless they use the expected handler name and Page World.
- Require the originating WebView to still belong to BrowserManager's live tabs.
- Enforce `@noframes`, `@match` / `@include`, and `@exclude` on the native side.
- Compare the frame URL's scheme/host with WebKit's security origin.
- Use the browser-owned frame URL for `@connect` host decisions and download Referer context; ignore the page-supplied `page` field.
- Preserve the existing empty-`@connect` compatibility behavior.

**Important limitation:** this is defense-in-depth only. The handler is still registered in `WKContentWorld.page`, and the session token remains visible to page-world JavaScript. A hostile page can still attempt to invoke the bridge for an enabled script whose scope matches the current frame. Do not call the bridge secure until Phase 2 removes privileged handlers from Page World.

**Verification required:** build, then test matching/non-matching pages, excluded URLs, main-frame vs iframe behavior, `@noframes`, SPA navigation, redirects, closed tabs, and existing GM APIs.

## Recommended implementation sequence

1. **Containment checks:** verify live WebView membership, frame URL/scheme, native `@match`/`@include`/`@exclude`, `@noframes`, and frame security-origin consistency before dispatching any privileged action.
2. **Isolated execution:** move userscript wrappers and the native bridge handler into a dedicated named `WKContentWorld` (iOS 16 minimum supports the relevant WebKit content-world APIs). Do not leave the privileged handler registered in the page world.
3. **Compatibility design:** document and test the change to `unsafeWindow`. Do not pretend isolated-world `window` is the page's `window`; provide a deliberately limited compatibility bridge only where it can be made safe.
4. **Privileged API review:** keep `@connect` semantics explicit; validate URL schemes, host matching, redirect destinations, header handling, download filenames, and message payload sizes. Preserve current script IDs and stored GM values.
5. **Lifecycle:** remove handlers/observers and clear menu-command state when a tab closes; reject messages from stale or detached WebViews.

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