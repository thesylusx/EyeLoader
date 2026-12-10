import Foundation
import WebKit

// MARK: - Model

/// One userscript (Tampermonkey-style). Only the header keys listed below are understood.
struct UserScript: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var code: String
    var enabled = true
    var sourceURL: URL?
}

extension UserScript {
    /// Values of `// @key value` lines inside the `==UserScript==` header block.
    private func headerValues(_ key: String) -> [String] {
        guard let start = code.range(of: "// ==UserScript=="),
              let end = code.range(of: "// ==/UserScript==", range: start.upperBound..<code.endIndex) else { return [] }
        let block = code[start.upperBound..<end.lowerBound]
        var out: [String] = []
        for line in block.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("//") else { continue }
            let body = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard body.hasPrefix("@" + key) else { continue }
            let rest = body.dropFirst(key.count + 1)
            guard let first = rest.first, first == " " || first == "\t" else { continue }
            let value = rest.trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { out.append(value) }
        }
        return out
    }

    var headerName: String? { headerValues("name").first }
    var matchPatterns: [String] { headerValues("match") + headerValues("include") }
    var excludePatterns: [String] { headerValues("exclude") + headerValues("exclude-match") }
    var runsAtDocumentStart: Bool { headerValues("run-at").first?.lowercased() == "document-start" }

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
                         forMainFrameOnly: true)
        }
    }

    /// @match / @include -> regular expression source. `*://*.site.com/*` also matches `site.com` itself.
    static func regex(forMatch pattern: String) -> String {
        if pattern == "<all_urls>" || pattern == "*" { return "^https?://.*$" }
        if pattern.count > 2, pattern.hasPrefix("/"), pattern.hasSuffix("/") {
            return String(pattern.dropFirst().dropLast())
        }
        var glob = pattern
        if glob.contains("://*.") {
            glob = glob.replacingOccurrences(of: "://*.", with: "://\u{1}")
        }
        var out = "^"
        for ch in glob {
            switch ch {
            case "*":
                out += ".*"
            case ".", "+", "?", "^", "$", "{", "}", "(", ")", "|", "[", "]", "\\":
                out += "\\" + String(ch)
            default:
                out.append(ch)
            }
        }
        out += "$"
        return out.replacingOccurrences(of: "\u{1}", with: "([^/]*\\.)?")
    }

    private static func jsonArray(_ values: [String]) -> String {
        guard let data = try? JSONEncoder().encode(values),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    private static func jsonString(_ value: String) -> String {
        String(jsonArray([value]).dropFirst().dropLast())
    }

    /// Page filter (@match / @include / @exclude), a few GM_ helpers, and a try/catch around the user's code.
    private static func wrap(_ script: UserScript) -> String {
        let include = jsonArray(script.matchPatterns.map(regex(forMatch:)))
        let exclude = jsonArray(script.excludePatterns.map(regex(forMatch:)))
        let name = jsonString(script.name)
        return #"""
        (function () {
          var inc = \#(include), exc = \#(exclude), href = location.href;
          function hit(list) {
            for (var i = 0; i < list.length; i++) {
              try { if (new RegExp(list[i]).test(href)) { return true; } } catch (e) {}
            }
            return false;
          }
          if (inc.length && !hit(inc)) { return; }
          if (hit(exc)) { return; }
          var unsafeWindow = window;
          function GM_addStyle(css) {
            var s = document.createElement("style");
            s.textContent = css;
            (document.head || document.documentElement).appendChild(s);
            return s;
          }
          function GM_getValue(k, d) {
            try { var v = localStorage.getItem("__eyeloader_gm_" + k); return v === null ? d : JSON.parse(v); } catch (e) { return d; }
          }
          function GM_setValue(k, v) { try { localStorage.setItem("__eyeloader_gm_" + k, JSON.stringify(v)); } catch (e) {} }
          function GM_deleteValue(k) { try { localStorage.removeItem("__eyeloader_gm_" + k); } catch (e) {} }
          function GM_log() { try { console.log.apply(console, arguments); } catch (e) {} }
          try {
        \#(script.code)
          } catch (e) {
            console.error("[EyeLoader userscript] " + \#(name), e);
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
        return script
    }

    func update(_ script: UserScript) {
        guard let index = scripts.firstIndex(where: { $0.id == script.id }) else { return }
        scripts[index] = script
        save()
    }

    func setEnabled(_ id: UUID, _ on: Bool) {
        guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
        scripts[index].enabled = on
        save()
    }

    func remove(at offsets: IndexSet) {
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

    private func save() {
        Persistence.save(scripts, key: Self.key)
    }
}
