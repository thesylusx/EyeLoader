import Foundation
import WebKit
import Combine
import UIKit
import UserNotifications
import UniformTypeIdentifiers

// MARK: - GM_setValue storage

/// Values of GM_setValue / GM_getValue, one bucket per script, shared by every page and tab.
/// Values are kept as JSON text (the page serialises them).
final class UserScriptValueStore {
    static let shared = UserScriptValueStore()
    private static let key = "eyeloader.userscripts.values"

    /// Fires after every change; BrowserManager then rebuilds the compiled scripts (fresh snapshot for new page loads).
    let changes = PassthroughSubject<Void, Never>()
    private var values: [String: [String: String]]

    private init() {
        values = Persistence.load([String: [String: String]].self, key: Self.key) ?? [:]
    }

    func snapshot(for id: UUID) -> [String: String] {
        values[id.uuidString] ?? [:]
    }

    func set(_ id: UUID, key: String, json: String) {
        var bucket = values[id.uuidString] ?? [:]
        bucket[key] = json
        values[id.uuidString] = bucket
        persist()
    }

    func delete(_ id: UUID, key: String) {
        guard var bucket = values[id.uuidString], bucket[key] != nil else { return }
        bucket[key] = nil
        values[id.uuidString] = bucket
        persist()
    }

    func removeAll(for id: UUID) {
        guard values[id.uuidString] != nil else { return }
        values[id.uuidString] = nil
        persist()
    }

    private func persist() {
        Persistence.save(values, key: Self.key)
        changes.send()
    }
}

// MARK: - Menu commands

/// One GM_registerMenuCommand entry, shown in the browser menu while its page is open.
struct ScriptCommand: Identifiable {
    let id: String
    let scriptID: UUID
    let scriptName: String
    let caption: String
}

// MARK: - Bridge

/// Native side of the GM_ API. Isolated-world userscript wrappers reach it through the `eyeloaderGM` message
/// handler (promise based, so every call gets exactly one reply). Each message carries the script id and a
/// random per-launch token; messages without a known, enabled script or with the wrong token are rejected.
final class UserScriptBridge: NSObject, ObservableObject, WKScriptMessageHandlerWithReply, UNUserNotificationCenterDelegate {
    static let shared = UserScriptBridge()
    static let handlerName = "eyeloaderGM"
    /// Random per app launch; compiled into every script and checked on every message.
    static let sessionToken = UUID().uuidString.replacingOccurrences(of: "-", with: "")

    /// Set by BrowserManager.
    var scriptProvider: ((UUID) -> UserScript?)?
    var liveWebViews: (() -> [WKWebView])?
    /// (address, open in foreground, tab that asked)
    var openTabHandler: ((URL, Bool, WKWebView) -> Void)?

    private struct CommandEntry {
        let command: ScriptCommand
        let commandID: String
        let frame: WKFrameInfo
    }

    @Published private var entries: [ObjectIdentifier: [CommandEntry]] = [:]
    private var loadObservers: [ObjectIdentifier: NSKeyValueObservation] = [:]
    private var running: [String: URLSessionDataTask] = [:]

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 60
        return URLSession(configuration: config)
    }()

    private override init() {
        super.init()
    }

    // MARK: Tabs

    /// A dedicated world shared by NovaSurf's userscript wrappers and native bridge only.
    /// Website JavaScript executes in WKContentWorld.page and cannot access this world's handler.
    static let contentWorld = WKContentWorld.world(name: "com.novasurf.userscripts")

    /// Registers the isolated-world message handler before the tab's first page load.
    /// Clears menu commands whenever that web view starts loading a new page.
    func attach(to webView: WKWebView) {
        let controller = webView.configuration.userContentController
        controller.addScriptMessageHandler(self, contentWorld: Self.contentWorld, name: Self.handlerName)
        let oid = ObjectIdentifier(webView)
        loadObservers[oid] = webView.observe(\.isLoading) { [weak self] wv, _ in
            if wv.isLoading { self?.clearCommands(oid) }
        }
    }

    func detach(_ webView: WKWebView) {
        let oid = ObjectIdentifier(webView)
        loadObservers[oid] = nil
        clearCommands(oid)
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: Self.handlerName,
            contentWorld: Self.contentWorld
        )
    }

    private func clearCommands(_ oid: ObjectIdentifier) {
        if entries[oid] != nil { entries[oid] = nil }
    }

    // MARK: Menu commands (UI)

    func commands(for webView: WKWebView) -> [ScriptCommand] {
        (entries[ObjectIdentifier(webView)] ?? []).map { $0.command }
    }

    func run(_ command: ScriptCommand, in webView: WKWebView) {
        guard let entry = entries[ObjectIdentifier(webView)]?.first(where: { $0.command.id == command.id }) else { return }
        let js = "(function(){var h=window[\(Self.js(Self.hubName))];var s=h&&h[\(Self.js(command.scriptID.uuidString))];if(s&&s.run){s.run(\(Self.js(entry.commandID)));}})();"
        webView.evaluateJavaScript(js, in: entry.frame, in: Self.contentWorld, completionHandler: nil)
    }

    // MARK: Messages

    /// Defense-in-depth checks before any privileged GM operation. The page-world token is not an
    /// authentication boundary; the native side independently checks tab, frame, origin and script scope.
    private func isAuthorizedMessage(_ message: WKScriptMessage,
                                     script: UserScript,
                                     webView: WKWebView) -> Bool {
        // The page world cannot access the handler registered in this named content world.
        guard message.world.name == Self.contentWorld.name,
              liveWebViews?().contains(where: { $0 === webView }) == true else { return false }

        let frame = message.frameInfo
        if script.noFrames && !frame.isMainFrame { return false }

        guard let url = frame.request.url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty else { return false }

        // A frame's request URL must agree with WebKit's security origin. Opaque and mismatched
        // origins are not allowed to invoke native capabilities.
        let origin = frame.securityOrigin
        let expectedPort = url.port ?? (scheme == "https" ? 443 : 80)
        guard origin.protocol.lowercased() == scheme,
              origin.host.lowercased() == host,
              origin.port == expectedPort else { return false }

        let href = url.absoluteString
        let included = script.matchPatterns.isEmpty
            || script.matchPatterns.contains { Self.matches(href, pattern: $0) }
        guard included else { return false }
        guard !script.excludePatterns.contains(where: { Self.matches(href, pattern: $0) }) else {
            return false
        }
        return true
    }

    private static func matches(_ href: String, pattern: String) -> Bool {
        let matcher = UserScriptCompiler.matcher(forMatch: pattern)
        var options: NSRegularExpression.Options = []
        if matcher[1].contains("i") { options.insert(.caseInsensitive) }
        if matcher[1].contains("m") { options.insert(.anchorsMatchLines) }
        if matcher[1].contains("s") { options.insert(.dotMatchesLineSeparators) }
        guard let expression = try? NSRegularExpression(pattern: matcher[0], options: options) else {
            return false
        }
        let range = NSRange(href.startIndex..<href.endIndex, in: href)
        return expression.firstMatch(in: href, range: range) != nil
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any],
              let token = body["token"] as? String, token == Self.sessionToken,
              let sid = body["script"] as? String, let scriptID = UUID(uuidString: sid),
              let type = body["type"] as? String,
              let script = scriptProvider?(scriptID), script.enabled,
              let webView = message.webView,
              isAuthorizedMessage(message, script: script, webView: webView) else {
            replyHandler(nil, "Rejected")
            return
        }

        switch type {
        case "setValue":
            guard let key = body["key"] as? String, let json = body["value"] as? String else {
                replyHandler(nil, "Bad value")
                return
            }
            UserScriptValueStore.shared.set(scriptID, key: key, json: json)
            broadcast(scriptID: scriptID, key: key, json: json, except: webView)
            replyHandler(true, nil)

        case "deleteValue":
            guard let key = body["key"] as? String else {
                replyHandler(nil, "Bad value")
                return
            }
            UserScriptValueStore.shared.delete(scriptID, key: key)
            broadcast(scriptID: scriptID, key: key, json: nil, except: webView)
            replyHandler(true, nil)

        case "setClipboard":
            guard let text = body["text"] as? String else {
                replyHandler(nil, "Clipboard text is missing")
                return
            }
            let format = (body["format"] as? String ?? "text").lowercased()
            DispatchQueue.main.async {
                if format == "html" || format == "text/html" {
                    UIPasteboard.general.setItems([[UTType.html.identifier: text]])
                } else {
                    UIPasteboard.general.string = text
                }
                replyHandler(true, nil)
            }

        case "notification":
            scheduleNotification(body, reply: replyHandler)

        case "xhr":
            performRequest(body, script: script, message: message, reply: replyHandler)

        case "xhrAbort":
            if let id = body["id"] as? String { running[id]?.cancel() }
            replyHandler(true, nil)

        case "download":
            startDownload(body, script: script, message: message, reply: replyHandler)

        case "openTab":
            guard let text = body["url"] as? String, let url = URL(string: text),
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let webView = webView else {
                replyHandler(nil, "Only http(s) addresses can be opened")
                return
            }
            openTabHandler?(url, body["active"] as? Bool ?? true, webView)
            replyHandler(true, nil)

        case "menuRegister":
            guard let webView = webView, let cid = body["id"] as? String,
                  let caption = body["caption"] as? String else {
                replyHandler(nil, "Bad command")
                return
            }
            let frameKey = "\(message.frameInfo.isMainFrame ? "main" : "sub"):\(message.frameInfo.request.url?.absoluteString ?? "")"
            let command = ScriptCommand(id: "\(sid)|\(cid)|\(frameKey)",
                                        scriptID: scriptID,
                                        scriptName: script.name,
                                        caption: caption)
            let entry = CommandEntry(command: command, commandID: cid, frame: message.frameInfo)
            let oid = ObjectIdentifier(webView)
            var list = entries[oid] ?? []
            list.removeAll { $0.command.id == command.id }
            list.append(entry)
            entries[oid] = list
            replyHandler(true, nil)

        case "menuUnregister":
            if let webView = webView, let cid = body["id"] as? String {
                let oid = ObjectIdentifier(webView)
                if var list = entries[oid] {
                    list.removeAll { $0.command.scriptID == scriptID && $0.commandID == cid }
                    entries[oid] = list.isEmpty ? nil : list
                }
            }
            replyHandler(true, nil)

        default:
            replyHandler(nil, "Unknown request")
        }
    }


    // MARK: GM_setClipboard / GM_notification

    /// Posts a local notification after checking/requesting the user's notification permission.
    private func scheduleNotification(_ body: [String: Any],
                                      reply: @escaping (Any?, String?) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let enqueue: () -> Void = {
                let content = UNMutableNotificationContent()
                content.title = (body["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                content.body = (body["text"] as? String) ?? ""
                content.sound = (body["silent"] as? Bool ?? false) ? nil : .default
                let request = UNNotificationRequest(
                    identifier: "userscript.\\(UUID().uuidString)",
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                )
                center.add(request) { error in
                    if let error = error {
                        reply(nil, error.localizedDescription)
                    } else {
                        reply(true, nil)
                    }
                }
            }

            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                enqueue()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                    if let error = error {
                        reply(nil, error.localizedDescription)
                    } else if granted {
                        enqueue()
                    } else {
                        reply(nil, "Notification permission was not granted")
                    }
                }
            case .denied:
                reply(nil, "Notifications are disabled for NovaSurf in iOS Settings")
            @unknown default:
                reply(nil, "Notification permission status is unavailable")
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    // MARK: Values -> other tabs

    /// Tells the other open tabs (main frame) that a value changed so GM_addValueChangeListener fires there too.
    private func broadcast(scriptID: UUID, key: String, json: String?, except source: WKWebView?) {
        let value = json.map { Self.js($0) } ?? "null"
        let js = "(function(){var h=window[\(Self.js(Self.hubName))];var s=h&&h[\(Self.js(scriptID.uuidString))];if(s&&s.remote){s.remote(\(Self.js(key)),\(value));}})();"
        for webView in liveWebViews?() ?? [] where webView !== source {
            webView.evaluateJavaScript(js, in: nil, in: Self.contentWorld, completionHandler: nil)
        }
    }

    private static var hubName: String { "__eyeGM_" + sessionToken }

    private static func js(_ text: String) -> String {
        guard let data = try? JSONEncoder().encode([text]),
              let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        return String(json.dropFirst().dropLast())
    }

    // MARK: GM_xmlhttpRequest

    /// @connect: with a list in the script header only those hosts (and their subdomains) are reachable, plus the
    /// page's own host. Without a list every http(s) host is allowed.
    static func connectAllowed(host: String, pageHost: String?, list: [String]) -> Bool {
        if list.isEmpty { return true }
        if let page = pageHost, page == host { return true }
        for raw in list {
            var entry = raw.lowercased()
            if entry == "*" { return true }
            if entry == "self" { continue }
            if entry.hasPrefix("*.") { entry = String(entry.dropFirst(2)) }
            if host == entry || host.hasSuffix("." + entry) { return true }
        }
        return false
    }

    private func performRequest(_ body: [String: Any],
                                script: UserScript,
                                message: WKScriptMessage,
                                reply: @escaping (Any?, String?) -> Void) {
        guard let id = body["id"] as? String,
              let text = body["url"] as? String, let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased() else {
            reply(nil, "Only http(s) addresses can be requested")
            return
        }
        let pageHost = message.frameInfo.request.url?.host?.lowercased()
        guard Self.connectAllowed(host: host, pageHost: pageHost, list: script.connectList) else {
            reply(nil, "Blocked by @connect: \(host) is not listed in the script header")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = (body["method"] as? String ?? "GET").uppercased()
        request.httpShouldHandleCookies = false
        if let ms = (body["timeout"] as? NSNumber)?.doubleValue, ms > 0 {
            request.timeoutInterval = ms / 1000
        }

        var names = Set<String>()
        if let headers = body["headers"] as? [String: Any] {
            for (key, value) in headers {
                request.setValue("\(value)", forHTTPHeaderField: key)
                names.insert(key.lowercased())
            }
        }
        if !names.contains("user-agent"), let agent = body["ua"] as? String, !agent.isEmpty {
            request.setValue(agent, forHTTPHeaderField: "User-Agent")
        }
        if let user = body["user"] as? String, !user.isEmpty, !names.contains("authorization") {
            let password = body["password"] as? String ?? ""
            let token = Data("\(user):\(password)".utf8).base64EncodedString()
            request.setValue("Basic \(token)", forHTTPHeaderField: "Authorization")
        }
        let method = request.httpMethod ?? "GET"
        if method != "GET" && method != "HEAD" {
            if let base64 = body["bodyBase64"] as? String, let data = Data(base64Encoded: base64) {
                request.httpBody = data
                if !names.contains("content-type"), let type = body["contentType"] as? String, !type.isEmpty {
                    request.setValue(type, forHTTPHeaderField: "Content-Type")
                }
            } else if let textBody = body["bodyText"] as? String {
                request.httpBody = Data(textBody.utf8)
            }
        }

        let anonymous = body["anonymous"] as? Bool ?? false
        let responseType = body["responseType"] as? String ?? ""
        let webView = message.webView
        let hasCookieHeader = names.contains("cookie")

        let launch: ([HTTPCookie]) -> Void = { [weak self] cookies in
            guard let self = self else {
                reply(nil, "Bridge unavailable")
                return
            }
            if !anonymous, !hasCookieHeader,
               let header = DownloadManager.cookieHeader(for: url, cookies: cookies) {
                request.setValue(header, forHTTPHeaderField: "Cookie")
            }
            let task = self.session.dataTask(with: request) { data, response, error in
                DispatchQueue.main.async {
                    self.finishRequest(id: id, url: url, data: data, response: response, error: error,
                                       responseType: responseType, webView: anonymous ? nil : webView, reply: reply)
                }
            }
            self.running[id] = task
            task.resume()
        }

        if anonymous || webView == nil {
            launch([])
        } else if let store = webView?.configuration.websiteDataStore.httpCookieStore {
            store.getAllCookies(launch)
        } else {
            launch([])
        }
    }

    private func finishRequest(id: String,
                               url: URL,
                               data: Data?,
                               response: URLResponse?,
                               error: Error?,
                               responseType: String,
                               webView: WKWebView?,
                               reply: (Any?, String?) -> Void) {
        running[id] = nil
        if let error = error as NSError? {
            if error.code == NSURLErrorCancelled {
                reply(["aborted": true], nil)
            } else if error.code == NSURLErrorTimedOut {
                reply(["timeout": true], nil)
            } else {
                reply(["error": error.localizedDescription], nil)
            }
            return
        }
        guard let http = response as? HTTPURLResponse else {
            reply(["error": "No HTTP response"], nil)
            return
        }
        let payload = data ?? Data()
        var headerText = ""
        for (key, value) in http.allHeaderFields {
            headerText += "\(key): \(value)\r\n"
        }
        var result: [String: Any] = [
            "status": http.statusCode,
            "statusText": Self.statusText(http.statusCode),
            "finalUrl": http.url?.absoluteString ?? url.absoluteString,
            "headers": headerText,
            "length": payload.count
        ]
        if responseType == "arraybuffer" || responseType == "blob" {
            result["base64"] = payload.base64EncodedString()
            result["mime"] = http.mimeType ?? ""
        } else {
            result["text"] = Self.decode(payload, http: http)
        }
        // Cookies the other site sets belong to the browser's cookie jar (like Tampermonkey).
        if let store = webView?.configuration.websiteDataStore.httpCookieStore,
           let fields = http.allHeaderFields as? [String: String] {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: http.url ?? url) {
                store.setCookie(cookie)
            }
        }
        reply(result, nil)
    }

    private static func decode(_ data: Data, http: HTTPURLResponse) -> String {
        if let name = http.textEncodingName {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let text = String(data: data, encoding: encoding) { return text }
            }
        }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    private static func statusText(_ code: Int) -> String {
        let known: [Int: String] = [
            200: "OK", 201: "Created", 202: "Accepted", 204: "No Content", 206: "Partial Content",
            301: "Moved Permanently", 302: "Found", 304: "Not Modified",
            400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 429: "Too Many Requests",
            500: "Internal Server Error", 502: "Bad Gateway", 503: "Service Unavailable"
        ]
        return known[code] ?? ""
    }

    // MARK: GM_download

    /// Hands the file to EyeLoader's own download engine (multi-part, background, shows up in Downloads).
    private func startDownload(_ body: [String: Any],
                               script: UserScript,
                               message: WKScriptMessage,
                               reply: @escaping (Any?, String?) -> Void) {
        guard let text = body["url"] as? String, let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased() else {
            reply(nil, "Only http(s) addresses can be downloaded")
            return
        }
        let pageURL = (body["page"] as? String).flatMap { URL(string: $0) } ?? message.frameInfo.request.url
        guard Self.connectAllowed(host: host, pageHost: pageURL?.host?.lowercased(), list: script.connectList) else {
            reply(nil, "Blocked by @connect: \(host) is not listed in the script header")
            return
        }

        var referer: URL? = pageURL
        if let headers = body["headers"] as? [String: Any] {
            for (key, value) in headers where key.lowercased() == "referer" || key.lowercased() == "referrer" {
                if let custom = URL(string: "\(value)") { referer = custom }
            }
        }
        let agent = body["ua"] as? String

        var name = (body["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if name.isEmpty {
            name = url.lastPathComponent.isEmpty ? (url.host ?? "download") : url.lastPathComponent
        }
        let ext = (name as NSString).pathExtension
        let base = DownloadManager.sanitize((name as NSString).deletingPathExtension)
        let fileName = ext.isEmpty ? base : base + "." + ext

        let start: ([HTTPCookie]) -> Void = { cookies in
            DownloadManager.shared.enqueue(url: url,
                                           suggestedName: fileName,
                                           referer: referer,
                                           userAgent: agent,
                                           cookies: cookies)
            reply(true, nil)
        }
        if let store = message.webView?.configuration.websiteDataStore.httpCookieStore {
            store.getAllCookies(start)
        } else {
            start([])
        }
    }
}
