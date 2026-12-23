import Foundation

enum BrowseSort: String, CaseIterable, Identifiable {
    case popular
    case topRated
    case newest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .popular: return "Popular"
        case .topRated: return "Best rated"
        case .newest: return "Newest"
        }
    }

    func tmdbValue(kind: MediaKind) -> String {
        switch (self, kind) {
        case (.popular, _):
            return "popularity.desc"
        case (.topRated, _):
            return "vote_average.desc"
        case (.newest, .movie):
            return "primary_release_date.desc"
        case (.newest, .tv):
            return "first_air_date.desc"
        }
    }
}

struct BrowseGenre: Identifiable, Hashable {
    let id: Int
    let name: String

    static func catalog(for kind: MediaKind) -> [BrowseGenre] {
        switch kind {
        case .movie:
            return [
                .init(id: 28, name: "Action"),
                .init(id: 12, name: "Adventure"),
                .init(id: 16, name: "Animation"),
                .init(id: 35, name: "Comedy"),
                .init(id: 80, name: "Crime"),
                .init(id: 99, name: "Documentary"),
                .init(id: 18, name: "Drama"),
                .init(id: 10751, name: "Family"),
                .init(id: 14, name: "Fantasy"),
                .init(id: 27, name: "Horror"),
                .init(id: 9648, name: "Mystery"),
                .init(id: 10749, name: "Romance"),
                .init(id: 878, name: "Sci-Fi"),
                .init(id: 53, name: "Thriller"),
                .init(id: 37, name: "Western"),
            ]
        case .tv:
            return [
                .init(id: 10759, name: "Action"),
                .init(id: 16, name: "Animation"),
                .init(id: 35, name: "Comedy"),
                .init(id: 80, name: "Crime"),
                .init(id: 99, name: "Documentary"),
                .init(id: 18, name: "Drama"),
                .init(id: 10751, name: "Family"),
                .init(id: 10762, name: "Kids"),
                .init(id: 9648, name: "Mystery"),
                .init(id: 10764, name: "Reality"),
                .init(id: 10765, name: "Sci-Fi"),
                .init(id: 37, name: "Western"),
            ]
        }
    }
}

struct BrowseQuery: Equatable {
    var kind: MediaKind
    var sort: BrowseSort = .popular
    var genreId: Int? = nil
    var providerIds: Set<Int> = []
    var watchRegion: String = Locale.current.region?.identifier.uppercased() ?? "US"
    var years: ClosedRange<Int>? = nil
    /// Brings its own rules; sort and genre don't apply on top.
    var collection: FilmCollection? = nil

    var request: DiscoverRequest {
        let date = kind == .movie ? "primary_release_date" : "first_air_date"
        var params: [String: String]
        if let collection {
            params = collection.params(type: kind == .movie ? .films : .shows, region: watchRegion)
        } else {
            params = ["sort_by": sort.tmdbValue(kind: kind)]
            params["with_genres"] = genreId.map(String.init)
            switch sort {
            case .popular: break
            // One person's 10 isn't the best there is.
            case .topRated: params["vote_count.gte"] = "300"
            case .newest:
                params["\(date).lte"] = HomeFeedLogic.key(.now, .current)
                params["vote_count.gte"] = "5"
            }
        }
        if let years {
            params["\(date).gte"] = "\(years.lowerBound)-01-01"
            params["\(date).lte"] = min("\(years.upperBound)-12-31", params["\(date).lte"] ?? "9999")
        }
        if !providerIds.isEmpty {
            params.merge(StreamingProviderOption.query(providerIds, region: watchRegion)) { _, new in new }
        }
        return .discover(kind, params)
    }
}
