import Foundation

/// Removes common advertising / campaign identifiers from top-level HTTP(S) navigation URLs.
/// This is URL hygiene, not a defense against browser fingerprinting or every tracking technique.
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

    static func clean(_ url: URL) -> URL {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems,
              !items.isEmpty else {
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
