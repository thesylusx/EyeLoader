# NovaSurf — Userscript Bridge Security Audit

Updated: 2026-12-25
Scope: source-level review of `EyeLoader/Library/UserScriptBridge.swift`, `EyeLoader/Library/UserScripts.swift`, and `EyeLoader/Browser/BrowserManager.swift` on current main.
Status: implementation in progress on `feature/profile-scout-native-bridge-security`. Initial isolated-world and native scope checks have been committed; full validation and device testing remain outstanding.

## Current architecture observed

- Each userscript wrapper is compiled into its own named `WKContentWorld`, separate from the website and other installed scripts.
- `eyeloaderGM` is registered only in the requesting script's isolated content world, not in `WKContentWorld.page`.
- Handler registrations are synchronized when scripts are added, removed, enabled, disabled, or globally toggled.
- The wrapper still embeds a per-launch session token; this is defense-in-depth, not the primary trust boundary.
- Native validation now checks the message content world, live WebView membership, frame/main-frame policy, HTTP(S) frame URL, security-origin host consistency, and the script's native-evaluated include/exclude scope before dispatching privileged actions.
- Menu command execution and cross-tab value broadcasts now target the isolated userscript world.
- Detaching a tab removes its bridge handler and cancels tracked XHR tasks owned by that WebView.
- `GM_xmlhttpRequest` and `GM_download` enforce the script's `@connect` list when it is non-empty. An empty `@connect` list currently means unrestricted HTTP(S) destinations; do not silently change that compatibility policy.
- The bridge exposes privileged native actions: persistent GM values, XHR, download queue insertion, opening tabs, and native menu commands.
- `unsafeWindow` is currently passed as the page world's `window`, so userscripts execute in the same JavaScript world as the page.

## Security findings

### Addressed in the current implementation branch
- The website page world no longer has the userscript bridge handler registered.
- The userscript compiler and bridge callbacks use a named isolated content world.
- Native-side live-tab, frame, URL-scope, origin-host, and `@noframes` checks run before privileged actions.
- Detached tabs have their message handler removed and their tracked XHR tasks cancelled.

### Remaining trust boundaries
- Each userscript now has a separate content world. Scripts cannot directly read one another's JavaScript globals through WebKit's world separation; their shared native capabilities remain governed by native script identity and scope checks.
- `unsafeWindow` does not expose the page's JavaScript global in isolated mode; compatibility with scripts that rely on page-global variables is not guaranteed.
- Redirect chains for `GM_xmlhttpRequest`, request size limits, URL/header validation, and asynchronous reply behavior still need a separate review and tests.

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