import SwiftUI

enum StreamingProviderOption: Int, CaseIterable, Identifiable, Hashable {
    case netflix = 8
    case prime = 119
    case disney = 337
    case max = 1899
    case hulu = 15
    case appleTV = 350
    case paramount = 531

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .netflix: return "Netflix"
        case .prime: return "Prime"
        case .disney: return "Disney+"
        case .max: return "Max"
        case .hulu: return "Hulu"
        case .appleTV: return "Apple TV+"
        case .paramount: return "Paramount+"
        }
    }

    /// TMDB watch-provider logo (stable enough for a curated short list).
    var logoPath: String {
        switch self {
        case .netflix: return "/rK1KljqmbvO9HQa1PBFLILWah72.png"
        case .prime: return "/gMZdpavHmxFNnLpMHwVxfqeux2g.png"
        case .disney: return "/5eZ872CghnHFLB1j8grszbrx0dx.png"
        case .max: return "/skypuy7SXuugIQeYg0IglmzoKaS.png"
        case .hulu: return "/44uAnmSqvA4yBOdbPWN8YgQHjWm.png"
        case .appleTV: return "/v9SnyvYt0U3KGgBH3Sbh3z4yODe.png"
        case .paramount: return "/4N4BMd0Mm0kHAmF7RZgL5lW3cwc.png"
        }
    }

    /// Alternate TMDB ids that map to the same service brand.
    var aliases: Set<Int> {
        switch self {
        // TMDB uses several Amazon / Prime ids by region and storefront.
        case .prime: return [9, 10, 119, 2100, 582]
        case .max: return [1899, 1825, 31]
        case .paramount: return [531, 2303, 2616, 633]
        default: return [rawValue]
        }
    }
}

extension StreamingProviderOption {
    /// Asks TMDB for titles on any of these services, under every id each one goes by.
    static func query(_ services: Set<Int>, region: String) -> [String: String] {
        let ids = services.reduce(into: Set<Int>()) { $0.formUnion(StreamingProviderOption(rawValue: $1)?.aliases ?? [$1]) }
        return [
            "with_watch_providers": ids.map(String.init).sorted().joined(separator: "|"),
            "watch_region": region,
            "with_watch_monetization_types": "flatrate|free|ads",
        ]
    }
}
