import Foundation
import WebKit

// MARK: - Model

/// When a script starts (`@run-at`). document-idle (the Tampermonkey default) runs at document end.
enum UserScriptRunAt: String {
    case start, body, end, idle
}

/// One userscript (Tampermonkey-style).
struct UserScript: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var code: String
    var enabled = true
    var sourceURL: URL?
    /// Downloaded `@require` files (address -> source), filled in after install / edit.
    var requireCache: [String: String]?
}

extension UserScript {
    /// Every `// @key value` line inside the `==UserScript==` header block (key lower-cased, value may be empty).
    private var headerEntries: [(key: String, value: String)] {
        guard let start = code.range(of: "==UserScript=="),
              let end = code.range(of: "==/UserScript==", range: start.upperBound..<code.endIndex) else { return [] }
        let block = code[start.upperBound..<end.lowerBound]
        var out: [(key: String, value: String)] = []
        for line in block.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("//") else { continue }
            let body = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard body.hasPrefix("@") else { continue }
            let afterAt = body.dropFirst()
            let keyEnd = afterAt.firstIndex(where: { $0 == " " || $0 == "\t" }) ?? afterAt.endIndex
            let key = String(afterAt[..<keyEnd]).lowercased()
            let value = afterAt[keyEnd...].trimmingCharacters(in: .whitespaces)
            out.append((key: key, value: value))
        }
        return out
    }

    private func headerValues(_ key: String) -> [String] {
        headerEntries.filter { $0.key == key && !$0.value.isEmpty }.map { $0.value }
    }

    var headerName: String? { headerValues("name").first }
    var versionText: String { headerValues("version").first ?? "" }
    var namespaceText: String { headerValues("namespace").first ?? "" }
    var descriptionText: String { headerValues("description").first ?? "" }
    var matchPatterns: [String] { headerValues("match") + headerValues("include") }
    var excludePatterns: [String] { headerValues("exclude") + headerValues("exclude-match") }
    /// `@connect` hosts for GM_xmlhttpRequest / GM_download (empty = no restriction).
    var connectList: [String] { headerValues("connect") }
    var requireURLs: [String] { headerValues("require") }
    /// `@noframes`: run in the top page only (otherwise in every frame whose address matches).
    var noFrames: Bool { headerEntries.contains { $0.key == "noframes" } }

    var runAt: UserScriptRunAt {
        let value = (headerValues("run-at").first ?? "").lowercased()
        switch value {
        case "document-start": return .start
        case "document-body": return .body
        case "document-end": return .end
        default: return .idle
        }
    }

    var runsAtDocumentStart: Bool { runAt == .start || runAt == .body }

    /// Native-side URL scope check. This mirrors the wrapper's include/exclude filtering before any privileged call.
    func allowsBridgeRequest(from url: URL) -> Bool {
        let includes = matchPatterns.map { UserScriptCompiler.matcher(forMatch: $0) }
        let excludes = excludePatterns.map { UserScriptCompiler.matcher(forMatch: $0) }
        func matches(_ rules: [[String]]) -> Bool {
            rules.contains { rule in
                guard rule.count == 2 else { return false }
                var options: NSRegularExpression.Options = []
                if rule[1].contains("i") { options.insert(.caseInsensitive) }
                if rule[1].contains("m") { options.insert(.anchorsMatchLines) }
                if rule[1].contains("s") { options.insert(.dotMatchesLineSeparators) }
                guard let regex = try? NSRegularExpression(pattern: rule[0], options: options) else { return false }
                let range = NSRange(url.absoluteString.startIndex..., in: url.absoluteString)
                return regex.firstMatch(in: url.absoluteString, range: range) != nil
            }
        }
        return (includes.isEmpty || matches(includes)) && !matches(excludes)
    }

    /// Short text for the list row.
    var scopeText: String {
        let patterns = matchPatterns
        if patterns.isEmpty { return "All pages" }
        if patterns.count == 1 { return patterns[0] }
        return "\(patterns[0]) +\(patterns.count - 1) more"
    }
}

// MARK: - Compiler (UserScript -> WKUserScript)

enum UserScriptCompiler {
    static func compile(_ scripts: [UserScript], enabled: Bool) -> [WKUserScript] {
        guard enabled else { return [] }
        return scripts.filter { $0.enabled }.map { script in
            WKUserScript(source: wrap(script),
                         injectionTime: script.runsAtDocumentStart ? .atDocumentStart : .atDocumentEnd,
                         forMainFrameOnly: script.noFrames,
                         in: UserScriptBridge.contentWorld(for: script.id))
        }
    }

    // MARK: Pattern matching

    /// Regular expression source of an `@match` / `@include` / `@exclude` pattern (kept for older callers).
    static func regex(forMatch pattern: String) -> String {
        matcher(forMatch: pattern)[0]
    }

    /// `[regex source, flags]` for the page-side filter (`new RegExp(source, flags)` against `location.href`).
    /// - `<all_urls>` / `*`: every http(s) page.
    /// - `/regex/flags`: used as written.
    /// - Match patterns (`*://*.site.com/path*`, `https://site.com/*`): scheme `*` = http + https, `*.site.com` = the
    ///   site itself and every subdomain, `*` in the path = anything, an optional port and #fragment are accepted.
    /// - Anything else (`*site.com*`, `http*://x.com/*`): glob where `*` is anything.
    static func matcher(forMatch rawPattern: String) -> [String] {
        let pattern = rawPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if pattern == "<all_urls>" || pattern == "*" { return ["^https?://.*$", "i"] }

        if pattern.count > 2, pattern.hasPrefix("/"),
           let close = pattern.lastIndex(of: "/"), close > pattern.startIndex {
            let flagText = String(pattern[pattern.index(after: close)...])
            if flagText.allSatisfy({ "gimsuyd".contains($0) }) {
                let body = String(pattern[pattern.index(after: pattern.startIndex)..<close])
                if !body.isEmpty { return [body, flagText.filter { "ims".contains($0) }] }
            }
        }

        if let sep = pattern.range(of: "://") {
            let scheme = String(pattern[..<sep.lowerBound]).lowercased()
            let rest = String(pattern[sep.upperBound...])
            if scheme == "*" || ["http", "https", "file", "ftp"].contains(scheme) {
                let slash = rest.firstIndex(of: "/")
                let host = slash.map { String(rest[..<$0]) } ?? rest
                let path = slash.map { String(rest[$0...]) } ?? ""

                var out = "^" + (scheme == "*" ? "https?" : escape(scheme, star: "[^/]*")) + "://"
                if host.isEmpty || host == "*" {
                    out += "[^/]*"
                } else if host.hasPrefix("*.") {
                    out += "([^/]*\\.)?" + escape(String(host.dropFirst(2)), star: "[^/]*")
                } else {
                    out += escape(host, star: "[^/]*")
                }
                if !host.contains(":") { out += "(:[0-9]+)?" }
                out += path.isEmpty ? "(/.*)?" : escape(path, star: ".*")
                out += "(#.*)?$"
                return [out, "i"]
            }
        }

        return ["^" + escape(pattern, star: ".*") + "$", "i"]
    }

    private static func escape(_ text: String, star: String) -> String {
        var out = ""
        for ch in text {
            if ch == "*" {
                out += star
            } else if "\\^$.|?+()[]{}".contains(ch) {
                out += "\\" + String(ch)
            } else {
                out.append(ch)
            }
        }
        return out
    }

    // MARK: Wrapper source

    private static func jsonText(_ value: Any) -> String? {
        if !(value is String) && !JSONSerialization.isValidJSONObject(value) { return nil }
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// API names handed to the user's code as function parameters (so nothing else of the wrapper is visible to it).
    private static let apiNames = [
        "GM_info", "GM_addStyle", "GM_getValue", "GM_setValue", "GM_deleteValue", "GM_listValues",
        "GM_addValueChangeListener", "GM_removeValueChangeListener", "GM_xmlhttpRequest", "GM_download",
        "GM_openInTab", "GM_registerMenuCommand", "GM_unregisterMenuCommand", "GM_log", "GM_setClipboard",
        "GM_notification", "GM"
    ]

    /// Page filter (@match / @include / @exclude), the GM_ API, @require files, run-at timing and a try/catch
    /// around the user's code. The GM_ internals live in their own closure; the user's code only sees the API names.
    private static func wrap(_ script: UserScript) -> String {
        let sid = jsonText(script.id.uuidString) ?? "\"\""
        let tok = jsonText(UserScriptBridge.sessionToken) ?? "\"\""
        let name = jsonText(script.name) ?? "\"\""
        let include = jsonText(script.matchPatterns.map { matcher(forMatch: $0) }) ?? "[]"
        let exclude = jsonText(script.excludePatterns.map { matcher(forMatch: $0) }) ?? "[]"
        let values = jsonText(UserScriptValueStore.shared.snapshot(for: script.id)) ?? "{}"
        let info: [String: Any] = [
            "script": [
                "name": script.name,
                "version": script.versionText,
                "namespace": script.namespaceText,
                "description": script.descriptionText,
                "matches": script.matchPatterns,
                "excludes": script.excludePatterns,
                "connects": script.connectList,
                "uuid": script.id.uuidString
            ] as [String: Any],
            "scriptHandler": "EyeLoader",
            "version": "1.0"
        ]
        let infoText = jsonText(info) ?? "{}"
        let runAt = jsonText(script.runAt.rawValue) ?? "\"idle\""
        let requireCode = script.requireURLs
            .compactMap { script.requireCache?[$0] }
            .joined(separator: "\n;\n")
        let params = (apiNames + ["unsafeWindow"]).joined(separator: ", ")
        let args = (apiNames.map { "__eyeGMApi." + $0 } + ["window"]).joined(separator: ", ")
        let apiObject = apiNames.map { "\($0): \($0)" }.joined(separator: ", ")

        return #"""
        (function () {
          var __eyeGMApi = (function () {
            var SID = \#(sid), TOK = \#(tok), NAME = \#(name);
            var inc = \#(include), exc = \#(exclude);
            var href = location.href;
            function hit(list) {
              for (var i = 0; i < list.length; i++) {
                try { if (new RegExp(list[i][0], list[i][1]).test(href)) { return true; } } catch (e) {}
              }
              return false;
            }
            if (inc.length && !hit(inc)) { return null; }
            if (hit(exc)) { return null; }

            var post = null, atobFn = null, btoaFn = null;
            try { var h = window.webkit.messageHandlers.eyeloaderGM; post = h.postMessage.bind(h); } catch (e) {}
            try { atobFn = window.atob.bind(window); btoaFn = window.btoa.bind(window); } catch (e) {}
            var cache = \#(values);
            var listeners = {}, listenerSeq = 0, cmds = {}, cmdSeq = 0, xhrSeq = 0;
            var GM_info = \#(infoText);

            function noop() {}
            function call(type, data) {
              if (!post) { return Promise.reject(new Error("EyeLoader bridge unavailable")); }
              var m = data || {};
              m.type = type; m.script = SID; m.token = TOK;
              return post(m);
            }
            function absURL(u) { try { return new URL(String(u), location.href).href; } catch (e) { return String(u); } }
            function safe(fn, arg) {
              if (typeof fn === "function") {
                try { fn(arg); } catch (e) { console.error("[EyeLoader userscript] " + NAME, e); }
              }
            }
            function has(k) { return Object.prototype.hasOwnProperty.call(cache, k); }
            function parse(t) { try { return JSON.parse(t); } catch (e) { return undefined; } }

            function GM_addStyle(css) {
              var s = document.createElement("style");
              s.textContent = css;
              var parent = document.head || document.documentElement;
              if (parent) { parent.appendChild(s); }
              else {
                document.addEventListener("DOMContentLoaded", function () {
                  (document.head || document.documentElement).appendChild(s);
                });
              }
              return s;
            }
            function GM_log() { try { console.log.apply(console, arguments); } catch (e) {} }
            function GM_setClipboard() { console.warn("[EyeLoader] GM_setClipboard is not supported"); }
            function GM_notification() { console.warn("[EyeLoader] GM_notification is not supported"); }

            // ---- values (native storage shared by all pages and tabs; reads are answered from a snapshot) ----
            function fire(k, o, n, remote) {
              for (var id in listeners) {
                var l = listeners[id];
                if (l && l.k === k) {
                  try { l.cb(k, o, n, remote); } catch (e) { console.error("[EyeLoader userscript] " + NAME, e); }
                }
              }
            }
            function GM_getValue(k, d) {
              k = String(k);
              if (!has(k)) { return d; }
              var v = parse(cache[k]);
              return v === undefined ? d : v;
            }
            function GM_setValue(k, v) {
              k = String(k);
              if (v === undefined) { GM_deleteValue(k); return; }
              var text;
              try { text = JSON.stringify(v); } catch (e) { return; }
              if (text === undefined) { GM_deleteValue(k); return; }
              var old = has(k) ? parse(cache[k]) : undefined;
              cache[k] = text;
              call("setValue", { key: k, value: text }).catch(noop);
              fire(k, old, v, false);
            }
            function GM_deleteValue(k) {
              k = String(k);
              if (!has(k)) { return; }
              var old = parse(cache[k]);
              delete cache[k];
              call("deleteValue", { key: k }).catch(noop);
              fire(k, old, undefined, false);
            }
            function GM_listValues() { return Object.keys(cache); }
            function GM_addValueChangeListener(k, cb) {
              var id = ++listenerSeq;
              listeners[id] = { k: String(k), cb: cb };
              return id;
            }
            function GM_removeValueChangeListener(id) { delete listeners[id]; }

            // ---- GM_xmlhttpRequest through the native URLSession (no CORS, cookies of the target site) ----
            function bytesFromB64(b) {
              var s = atobFn(b), n = s.length, a = new Uint8Array(n);
              for (var i = 0; i < n; i++) { a[i] = s.charCodeAt(i); }
              return a;
            }
            function b64FromBuffer(buf) {
              var a = new Uint8Array(buf), s = "", step = 8192;
              for (var i = 0; i < a.length; i += step) { s += String.fromCharCode.apply(null, a.subarray(i, i + step)); }
              return btoaFn(s);
            }
            function prepareBody(data) {
              if (data === undefined || data === null) { return Promise.resolve({}); }
              if (typeof data === "string") { return Promise.resolve({ text: data }); }
              try {
                var r = new Response(data);
                var ct = r.headers.get("Content-Type") || "";
                return r.arrayBuffer().then(function (buf) { return { base64: b64FromBuffer(buf), type: ct }; });
              } catch (e) { return Promise.resolve({ text: String(data) }); }
            }
            function GM_xmlhttpRequest(d) {
              d = d || {};
              var id = SID + ":" + (++xhrSeq), finished = false;
              var rt = d.responseType || "";
              var target = absURL(d.url);
              function success(r) {
                var res = {
                  readyState: 4, status: r.status, statusText: r.statusText || "", responseHeaders: r.headers || "",
                  finalUrl: r.finalUrl || target, responseText: "", response: null, responseXML: null,
                  context: d.context, lengthComputable: true, loaded: r.length || 0, total: r.length || 0
                };
                if (typeof r.base64 === "string") {
                  var bytes = bytesFromB64(r.base64);
                  res.response = (rt === "blob") ? new Blob([bytes], { type: r.mime || "" }) : bytes.buffer;
                } else {
                  res.responseText = r.text || "";
                  if (rt === "json") { try { res.response = JSON.parse(res.responseText); } catch (e) { res.response = null; } }
                  else if (rt === "document") {
                    try { res.response = res.responseXML = new DOMParser().parseFromString(res.responseText, "text/html"); } catch (e) {}
                  } else { res.response = res.responseText; }
                }
                return res;
              }
              function failure(extra) {
                var o = { readyState: 4, status: 0, statusText: "", responseHeaders: "", finalUrl: target, responseText: "", response: null, context: d.context };
                for (var k in extra) { o[k] = extra[k]; }
                return o;
              }
              function end(kind, payload) {
                if (finished) { return; }
                finished = true;
                safe(d.onreadystatechange, payload);
                if (kind === "load") { safe(d.onprogress, payload); safe(d.onload, payload); }
                else if (kind === "timeout") { safe(d.ontimeout, payload); }
                else if (kind === "abort") { safe(d.onabort, payload); }
                else { safe(d.onerror, payload); }
                safe(d.onloadend, payload);
              }
              prepareBody(d.data).then(function (b) {
                if (finished) { return null; }
                safe(d.onloadstart, { readyState: 1, status: 0, context: d.context });
                return call("xhr", {
                  id: id, method: String(d.method || "GET").toUpperCase(), url: target, headers: d.headers || {},
                  bodyText: b.text, bodyBase64: b.base64, contentType: b.type, timeout: d.timeout || 0,
                  anonymous: !!d.anonymous, user: d.user, password: d.password, responseType: rt,
                  ua: navigator.userAgent, page: location.href
                });
              }).then(function (r) {
                if (!r) { return; }
                if (r.aborted) { end("abort", failure({ error: "aborted" })); }
                else if (r.timeout) { end("timeout", failure({ error: "timeout" })); }
                else if (r.error) { end("error", failure({ error: r.error })); }
                else { end("load", success(r)); }
              }, function (e) {
                end("error", failure({ error: String((e && e.message) || e) }));
              });
              return {
                abort: function () {
                  if (finished) { return; }
                  end("abort", failure({ error: "aborted" }));
                  call("xhrAbort", { id: id }).catch(noop);
                }
              };
            }

            // ---- GM_download: handed to EyeLoader's own download engine (onload = download queued) ----
            function GM_download(a, b) {
              var d = (typeof a === "string") ? { url: a, name: b } : (a || {});
              var url = absURL(d.url);
              if (!/^https?:/i.test(url)) {
                safe(d.onerror, { error: "not_supported", details: "Only http(s) addresses can be downloaded" });
                return { abort: noop };
              }
              call("download", { url: url, name: d.name || "", headers: d.headers || {}, ua: navigator.userAgent, page: location.href })
                .then(function () { safe(d.onload, {}); },
                      function (e) { safe(d.onerror, { error: "not_succeeded", details: String((e && e.message) || e) }); });
              return { abort: noop };
            }

            // ---- GM_openInTab / menu commands ----
            function GM_openInTab(url, opts) {
              var active = true;
              if (typeof opts === "boolean") { active = !opts; }
              else if (opts && typeof opts === "object") {
                if (opts.active === false || opts.loadInBackground === true) { active = false; }
              }
              call("openTab", { url: absURL(url), active: active }).catch(noop);
              return { closed: false, onclose: null, close: noop };
            }
            function GM_registerMenuCommand(caption, fn, opt) {
              var id = (opt && typeof opt === "object" && opt.id) ? String(opt.id) : String(++cmdSeq);
              cmds[id] = fn;
              call("menuRegister", { id: id, caption: String(caption) }).catch(noop);
              return id;
            }
            function GM_unregisterMenuCommand(id) {
              id = String(id);
              delete cmds[id];
              call("menuUnregister", { id: id }).catch(noop);
            }

            // Native side -> page: changed values from other tabs, menu command taps (name carries the session token).
            var HUB = "__eyeGM_" + TOK, hub = window[HUB];
            if (!hub) {
              hub = {};
              try { Object.defineProperty(window, HUB, { value: hub }); } catch (e) { window[HUB] = hub; }
            }
            hub[SID] = {
              remote: function (k, text) {
                var old = has(k) ? parse(cache[k]) : undefined;
                if (text === null) { delete cache[k]; fire(k, old, undefined, true); }
                else { cache[k] = text; fire(k, old, parse(text), true); }
              },
              run: function (id) {
                var f = cmds[id];
                if (typeof f === "function") {
                  try { f(); } catch (e) { console.error("[EyeLoader userscript] " + NAME, e); }
                }
              }
            };

            var GM = {
              info: GM_info,
              getValue: function (k, d) { return Promise.resolve(GM_getValue(k, d)); },
              setValue: function (k, v) { GM_setValue(k, v); return Promise.resolve(); },
              deleteValue: function (k) { GM_deleteValue(k); return Promise.resolve(); },
              listValues: function () { return Promise.resolve(GM_listValues()); },
              addValueChangeListener: function (k, cb) { return Promise.resolve(GM_addValueChangeListener(k, cb)); },
              removeValueChangeListener: function (id) { GM_removeValueChangeListener(id); return Promise.resolve(); },
              xmlHttpRequest: function (d) {
                d = d || {};
                var ctl, p = new Promise(function (resolve, reject) {
                  var c = {};
                  for (var k in d) { c[k] = d[k]; }
                  c.onload = function (r) { safe(d.onload, r); resolve(r); };
                  c.onerror = function (r) { safe(d.onerror, r); reject(r); };
                  c.ontimeout = function (r) { safe(d.ontimeout, r); reject(r); };
                  c.onabort = function (r) { safe(d.onabort, r); reject(r); };
                  ctl = GM_xmlhttpRequest(c);
                });
                p.abort = function () { if (ctl) { ctl.abort(); } };
                return p;
              },
              download: GM_download,
              openInTab: GM_openInTab,
              registerMenuCommand: GM_registerMenuCommand,
              unregisterMenuCommand: GM_unregisterMenuCommand,
              addStyle: function (css) { return Promise.resolve(GM_addStyle(css)); },
              log: GM_log,
              setClipboard: GM_setClipboard,
              notification: GM_notification
            };

            return { \#(apiObject) };
          })();
          if (!__eyeGMApi) { return; }

          function __eyeGMRun() {
            (function (\#(params)) {
              try {
        \#(requireCode)
        \#(script.code)
              } catch (e) {
                console.error("[EyeLoader userscript] " + \#(name), e);
              }
            }).call(window, \#(args));
          }

          if (\#(runAt) === "body" && !document.body) {
            var __eyeGMWait = new MutationObserver(function () {
              if (document.body) { __eyeGMWait.disconnect(); __eyeGMRun(); }
            });
            __eyeGMWait.observe(document.documentElement || document, { childList: true, subtree: true });
          } else {
            __eyeGMRun();
          }
        })();
        """#
    }
}

// MARK: - Store

final class UserScriptStore: ObservableObject {
    private static let key = "eyeloader.userscripts"
    private static let enabledKey = "eyeloader.userscripts.enabled"

    @Published private(set) var scripts: [UserScript]
    /// Master switch: off = no script runs.
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: Self.enabledKey) }
    }

    init() {
        scripts = Persistence.load([UserScript].self, key: Self.key) ?? []
        enabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    var compiled: [WKUserScript] {
        UserScriptCompiler.compile(scripts, enabled: enabled)
    }

    /// Adds a script (or refreshes the one installed from the same link).
    @discardableResult
    func add(code: String, name: String? = nil, sourceURL: URL? = nil) -> UserScript {
        var script = UserScript(name: "", code: code, sourceURL: sourceURL)
        let typed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !typed.isEmpty {
            script.name = typed
        } else {
            script.name = script.headerName ?? sourceURL?.lastPathComponent ?? "Userscript"
        }
        if let url = sourceURL, let index = scripts.firstIndex(where: { $0.sourceURL == url }) {
            script.id = scripts[index].id
            script.enabled = scripts[index].enabled
            scripts[index] = script
        } else {
            scripts.insert(script, at: 0)
        }
        save()
        refreshRequires(for: script.id)
        return script
    }

    func update(_ script: UserScript) {
        guard let index = scripts.firstIndex(where: { $0.id == script.id }) else { return }
        scripts[index] = script
        save()
        refreshRequires(for: script.id)
    }

    func setEnabled(_ id: UUID, _ on: Bool) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].enabled = on
        save()
    }

    func remove(at offsets: IndexSet) {
        for index in offsets where scripts.indices.contains(index) {
            UserScriptValueStore.shared.removeAll(for: scripts[index].id)
        }
        scripts.remove(atOffsets: offsets)
        save()
    }

    /// Downloads a `.user.js` file and stores it.
    func install(from url: URL) async throws -> UserScript {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        guard let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw URLError(.cannotDecodeContentData)
        }
        return await MainActor.run { self.add(code: text, sourceURL: url) }
    }

    /// Fetches the `@require` files that are not cached yet; the scripts are recompiled once they arrive.
    func refreshRequires(for id: UUID) {
        guard let script = scripts.first(where: { $0.id == id }) else { return }
        let missing = script.requireURLs.filter { (script.requireCache?[$0] ?? "").isEmpty }
        guard !missing.isEmpty else { return }
        Task {
            var fetched: [String: String] = [:]
            for raw in missing {
                guard let url = Self.requireAddress(raw) else { continue }
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                guard let result = try? await URLSession.shared.data(for: request) else { continue }
                if let http = result.1 as? HTTPURLResponse, !(200...299).contains(http.statusCode) { continue }
                if let text = String(data: result.0, encoding: .utf8) { fetched[raw] = text }
            }
            guard !fetched.isEmpty else { return }
            await MainActor.run {
                guard let index = self.scripts.firstIndex(where: { $0.id == id }) else { return }
                var cache = self.scripts[index].requireCache ?? [:]
                for (key, value) in fetched { cache[key] = value }
                self.scripts[index].requireCache = cache
                self.save()
            }
        }
    }

    private static func requireAddress(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespaces)
        if let hash = text.firstIndex(of: "#") { text = String(text[..<hash]) }
        if text.hasPrefix("//") { text = "https:" + text }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    private func save() {
        Persistence.save(scripts, key: Self.key)
    }
}
