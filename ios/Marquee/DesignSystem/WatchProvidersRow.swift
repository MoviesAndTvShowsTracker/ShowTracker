import SwiftUI

struct WatchProvider: Decodable, Identifiable, Hashable, Sendable {
    var id: Int { provider_id }
    let provider_id: Int
    let provider_name: String
    let logo_path: String?
}

struct WatchProviderRegion: Decodable, Sendable {
    let flatrate: [WatchProvider]?
    let ads: [WatchProvider]?
    let free: [WatchProvider]?
    let rent: [WatchProvider]?
    let buy: [WatchProvider]?

    var stream: [WatchProvider] {
        var seen = Set<Int>()
        var out: [WatchProvider] = []
        for p in (flatrate ?? []) + (free ?? []) + (ads ?? []) {
            if seen.insert(p.provider_id).inserted { out.append(p) }
        }
        return out
    }
}

struct WatchProviderResponse: Decodable, Sendable {
    let results: [String: WatchProviderRegion]?
}

enum WatchProviderService {
    /// Prefer the user's region without GPS: Settings override → device Locale → US.
    @MainActor
    static func preferredRegion(preferences: AppPreferences? = nil) -> String {
        if let preferences {
            return preferences.resolvedWatchRegion
        }
        if let region = Locale.current.region?.identifier, region.count == 2 {
            return region.uppercased()
        }
        return "US"
    }

    static func load(
        kind: MediaKind,
        id: Int,
        preferredRegion: String? = nil
    ) async -> (providers: [WatchProvider], region: String?) {
        let path = kind == .movie ? "/api/tmdb/movie/\(id)/watch/providers" : "/api/tmdb/tv/\(id)/watch/providers"
        guard let res: WatchProviderResponse = try? await APIClient.shared.get(path, auth: false) else {
            return ([], nil)
        }
        let results = res.results ?? [:]
        let preferred = (preferredRegion ?? "US").uppercased()
        var order = [preferred, "US", "CA", "GB"]
        // Keep unique while preserving priority.
        var seen = Set<String>()
        order = order.filter { seen.insert($0).inserted }

        for region in order {
            if let list = results[region]?.stream, !list.isEmpty {
                return (Array(list.prefix(8)), region)
            }
        }
        // Last resort: first non-empty region (sorted for stability — not random dict order).
        for region in results.keys.sorted() {
            if let list = results[region]?.stream, !list.isEmpty {
                return (Array(list.prefix(8)), region)
            }
        }
        return ([], nil)
    }

    static func regionDisplayName(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }
}

enum WatchProviderLinks {
    static func url(for provider: WatchProvider, region: String?) -> URL {
        let query = provider.provider_name
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "stream"
        let locale = (region ?? "us").lowercased()
        if let justWatch = URL(string: "https://www.justwatch.com/\(locale)/provider/\(provider.provider_id)") {
            return justWatch
        }
        return URL(string: "https://www.justwatch.com/search?q=\(query)")!
    }
}

struct WatchProvidersRow: View {
    @Environment(\.marqueeTheme) private var theme
    let providers: [WatchProvider]
    var region: String?

    var body: some View {
        if !providers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    SectionKicker(text: "Where to watch")
                    Spacer()
                    if let region {
                        Text(WatchProviderService.regionDisplayName(region)).houseText(.caption).foregroundStyle(theme.muted)
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(providers) { provider in
                            Link(destination: WatchProviderLinks.url(for: provider, region: region)) {
                                HStack(spacing: 8) {
                                    CachedAsyncImage(url: AppConfig.posterURL(path: provider.logo_path, size: "w92"))
                                        .frame(width: 28, height: 28)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    Text(provider.provider_name).houseText(.row).foregroundStyle(theme.ink).lineLimit(1)
                                }
                                .padding(.leading, 8)
                                .padding(.trailing, 16)
                                .frame(minHeight: 44)
                                .background(theme.soft, in: Capsule())
                            }
                            .buttonStyle(PressablePosterStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, -20)
            }
        }
    }
}
