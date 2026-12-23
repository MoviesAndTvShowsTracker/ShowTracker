import Foundation

/// One list to ask TMDB for.
struct DiscoverRequest {
    let kind: MediaKind
    let path: String
    var params: [String: String] = [:]

    static func discover(_ kind: MediaKind, _ params: [String: String]) -> DiscoverRequest {
        DiscoverRequest(kind: kind, path: kind == .movie ? "discover/movie" : "discover/tv", params: params.merging(["include_adult": "false"]) { a, _ in a })
    }
}

/// The rows on Search before you type, in order.
enum DiscoverShelf: String, CaseIterable {
    case feature, topTen, services, inCinemas, newShows, comingThisWeek

    static func shown(for type: LibraryType) -> [DiscoverShelf] {
        allCases.filter {
            switch $0 {
            case .inCinemas: type != .shows
            case .newShows: type != .films
            default: true
            }
        }
    }

    func title(for type: LibraryType) -> String {
        switch self {
        case .feature: "Trending this week"
        case .topTen: type == .shows ? "Top 10 shows" : "Top 10 films"
        case .services: "On your services"
        case .inCinemas: "In cinemas"
        case .newShows: "New shows"
        case .comingThisWeek: "Coming this week"
        }
    }

    /// Dates are days on the phone's calendar, not the server's.
    func requests(type: LibraryType, region: String, services: Set<Int>, now: Date = .now, calendar: Calendar = .current) -> [DiscoverRequest] {
        func day(_ offset: Int) -> String {
            HomeFeedLogic.key(calendar.date(byAdding: .day, value: offset, to: now) ?? now, calendar)
        }
        let inTheatres = ["with_release_type": "2|3", "region": region, "sort_by": "popularity.desc"]
        let drama = ["with_original_language": "en|ko|ja|es|fr|de", "without_genres": "10763,10767", "sort_by": "popularity.desc"]
        let films: DiscoverRequest?, shows: DiscoverRequest?
        switch self {
        case .feature:
            let list = switch type { case .all: "all"; case .films: "movie"; case .shows: "tv" }
            return [DiscoverRequest(kind: type == .shows ? .tv : .movie, path: "trending/\(list)/week")]
        case .topTen:
            return [type == .shows ? DiscoverRequest(kind: .tv, path: "trending/tv/week") : DiscoverRequest(kind: .movie, path: "trending/movie/week")]
        case .services:
            guard !services.isEmpty else { return [] }
            let on = StreamingProviderOption.query(services, region: region)
            films = .discover(.movie, on.merging(["sort_by": "popularity.desc", "vote_count.gte": "50"]) { a, _ in a })
            shows = .discover(.tv, on.merging(drama.merging(["vote_count.gte": "50"]) { a, _ in a }) { a, _ in a })
        case .inCinemas:
            films = .discover(.movie, inTheatres.merging(["release_date.gte": day(-45), "release_date.lte": day(0)]) { a, _ in a })
            shows = nil
        case .newShows:
            films = nil
            shows = .discover(.tv, drama.merging(["first_air_date.gte": day(-60), "first_air_date.lte": day(0)]) { a, _ in a })
        case .comingThisWeek:
            films = .discover(.movie, inTheatres.merging(["release_date.gte": day(1), "release_date.lte": day(7)]) { a, _ in a })
            shows = .discover(.tv, drama.merging(["first_air_date.gte": day(1), "first_air_date.lte": day(7)]) { a, _ in a })
        }
        return [type == .shows ? nil : films, type == .films ? nil : shows].compactMap { $0 }
    }

    /// One from each list in turn, each title once.
    static func takeTurns<Item: Hashable>(_ lists: [[Item]]) -> [Item] {
        var seen = Set<Item>()
        return (0..<(lists.map(\.count).max() ?? 0)).flatMap { row in
            lists.compactMap { row < $0.count ? $0[row] : nil }
        }.filter { seen.insert($0).inserted }
    }

    /// The big one on top: something you haven't seen, if there is one.
    @MainActor
    static func feature(_ items: [MediaItem]) -> MediaItem? {
        feature(items) { LibraryStore.shared.hasSeen($0.id, kind: $0.kind) }
    }

    static func feature(_ items: [MediaItem], seen: (MediaItem) -> Bool) -> MediaItem? {
        let pictured = items.filter { $0.backdrop_path != nil }
        return pictured.first { !seen($0) } ?? pictured.first
    }
}

/// Ready-made ways in, for when you don't know what you want.
enum FilmCollection: String, CaseIterable {
    case under95, hiddenGems, oneSeason, rainyNight

    var title: String {
        switch self {
        case .under95: "Under 95 minutes"
        case .hiddenGems: "Hidden gems"
        case .oneSeason: "One season only"
        case .rainyNight: "Rainy night"
        }
    }

    static func shown(for type: LibraryType) -> [FilmCollection] {
        switch type {
        case .all: allCases
        case .films: allCases.filter { $0 != .oneSeason }
        case .shows: allCases.filter { $0 != .under95 }
        }
    }

    func kind(for type: LibraryType) -> MediaKind {
        self == .oneSeason || (type == .shows && self != .under95) ? .tv : .movie
    }

    func params(type: LibraryType, region: String) -> [String: String] {
        let films = kind(for: type) == .movie
        switch self {
        case .under95:
            return ["sort_by": "popularity.desc", "with_runtime.gte": "60", "with_runtime.lte": "95",
                    "vote_average.gte": "7.2", "vote_count.gte": "1500"]
        case .hiddenGems:
            // Loved by hundreds, not thousands, and out long enough for the score to mean something.
            let settled = HomeFeedLogic.key(Calendar.current.date(byAdding: .day, value: -180, to: .now) ?? .now, .current)
            return films
                ? ["sort_by": "popularity.desc", "vote_average.gte": "7.3", "vote_count.gte": "300", "vote_count.lte": "2500",
                   "primary_release_date.gte": "1990-01-01", "primary_release_date.lte": settled, "without_genres": "99,10402"]
                : ["sort_by": "vote_average.desc", "vote_average.gte": "7.8", "vote_count.gte": "250", "vote_count.lte": "900",
                   "first_air_date.gte": "2008-01-01", "first_air_date.lte": settled, "with_genres": "18|80|9648|10765", "without_genres": "16,10762,10764,10767,10763,10766,99"]
        case .oneSeason:
            return ["sort_by": "popularity.desc", "with_type": "2", "vote_average.gte": "7.5", "vote_count.gte": "300"]
        case .rainyNight:
            return films
                ? ["sort_by": "popularity.desc", "with_genres": "9648,53", "vote_average.gte": "7.4", "vote_count.gte": "3000"]
                : ["sort_by": "popularity.desc", "with_genres": "9648,18", "vote_average.gte": "7.6", "vote_count.gte": "500"]
        }
    }
}
