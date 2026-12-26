import Foundation

/// Removes common campaign identifiers from top-level HTTP(S) navigation URLs.
/// This is URL hygiene, not anti-fingerprinting or comprehensive tracking protection.
enum TrackingProtection {
    private static let trackingParameters: Set<String> = [
        "fbclid", "gclid", "dclid", "gclsrc", "gbraid", "wbraid",
        "msclkid", "twclid", "ttclid", "li_fat_id",
        "mc_cid", "mc_eid", "igshid", "yclid", "ymclid",
        "_ga", "_gl", "gad_source", "gad_campaignid", "srsltid",
        "_hsenc", "_hsmi", "mkt_tok", "vero_conv", "vero_id",
        "rb_clickid", "oly_anon_id", "oly_enc_id", "epik",
        "ref_src", "ref_url"
    ]

    /// Avoid changing common signed / expiring URLs: even one removed query item can invalidate them.
    private static let signatureParameters: Set<String> = [
        "signature", "sig", "token", "access_token", "download_token",
        "expires", "expiry", "policy", "key-pair-id", "awsaccesskeyid",
        "googleaccessid", "jwt", "hmac", "hash", "hdnts", "__gda__"
    ]

    private static func isSigned(_ items: [URLQueryItem]) -> Bool {
        items.contains { item in
            let name = item.name.lowercased()
            return signatureParameters.contains(name)
                || name.hasPrefix("x-amz-")
                || name.hasPrefix("x-goog-")
                || name.hasPrefix("x-ms-")
        }
    }

    static func clean(_ url: URL) -> URL {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems,
              !items.isEmpty,
              !isSigned(items) else {
            return url
        }

        let retained = items.filter { item in
            let name = item.name.lowercased()
            return !name.hasPrefix("utm_") && !trackingParameters.contains(name)
        }

        guard retained.count != items.count else { return url }
        components.queryItems = retained.isEmpty ? nil : retained
        return components.url ?? url
    }
}
