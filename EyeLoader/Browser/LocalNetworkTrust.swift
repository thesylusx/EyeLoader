import WebKit

/// Private / local network hosts (router admin pages and similar) that often use self-signed certificates.
enum LocalNetworkHost {
    static func isPrivate(_ rawHost: String) -> Bool {
        let host = rawHost.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]."))
        if host.hasSuffix(".local") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        let octets = parts.compactMap { UInt8($0) }
        guard octets.count == 4 else { return false }
        switch (octets[0], octets[1]) {
        case (10, _): return true                  // 10.0.0.0/8
        case (192, 168): return true               // 192.168.0.0/16
        case (172, 16...31): return true           // 172.16.0.0/12
        default: return false
        }
    }
}

extension BrowserTab {
    /// Accepts an invalid / self-signed server certificate ONLY for private local hosts (see `LocalNetworkHost`).
    /// Every other host (and every other challenge type) keeps the normal system TLS validation.
    func webView(_ webView: WKWebView,
                 didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              LocalNetworkHost.isPrivate(space.host),
              let trust = space.serverTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}
