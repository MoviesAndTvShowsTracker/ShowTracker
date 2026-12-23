import Foundation

/// Something you could finish tonight: the next episode of a show, or a film you saved.
struct TonightCandidate: Identifiable, Equatable {
    enum Source {
        case episode(UpNextItem), film(FavoriteMovieDoc)
    }

    let id: String
    let title: String
    let detail: String
    let minutes: Int
    let source: Source

    var isShow: Bool {
        if case .episode = source { return true }
        return false
    }

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.title == b.title && a.detail == b.detail && a.minutes == b.minutes
    }
}

struct TonightResult: Equatable {
    let pick: TonightCandidate?
    let also: [TonightCandidate]
    let count: Int
    let quickest: TonightCandidate?
}

/// What fits in the time you have (spec section 10).
enum TonightPicker {
    static let range = 30...180
    static let step = 5
    /// How close to the time chosen counts as a good fit.
    private static let band = 15

    /// Shows by when you last watched, then films by when you saved them. Aired, with a known length, only.
    static func candidates(feed: HomeFeed, today: Date, calendar: Calendar = .house) -> [TonightCandidate] {
        let episodes = feed.upNext.compactMap { item -> TonightCandidate? in
            guard HomeFeedLogic.trailing(for: item, today: today, calendar: calendar) == .mark,
                  let minutes = item.minutes, let next = item.track.showProgress.next
            else { return nil }
            // No air date came with it, and everything aired is watched: the next one isn't out.
            if item.nextAirDate == nil, let aired = item.track.airedEpisodeCount, aired > 0,
               (item.track.watchedEpisodeCount ?? 0) >= aired { return nil }
            return TonightCandidate(id: "tv-\(item.id)", title: item.track.tvTitle ?? "Show", detail: next.line, minutes: minutes, source: .episode(item))
        }
        let films = feed.films.compactMap { film -> TonightCandidate? in
            guard let minutes = film.runtime, minutes > 0 else { return nil }
            return TonightCandidate(id: "movie-\(film.movieId)", title: film.movieTitle ?? "Film", detail: "Film, on your watchlist", minutes: minutes, source: .film(film))
        }
        return episodes + films
    }

    /// Only the shows you're both on the same episode of.
    @MainActor
    static func together(_ all: [TonightCandidate], _ pair: PairStore) -> [TonightCandidate] {
        all.filter {
            guard case .episode(let item) = $0.source else { return false }
            return pair.isInStep(item.id, next: item.track.showProgress.next)
        }
    }

    static func result(minutes: Int, from all: [TonightCandidate]) -> TonightResult {
        let noLimit = minutes >= range.upperBound
        let fits = noLimit ? all : all.filter { $0.minutes <= minutes }
        let close = noLimit ? all : fits.filter { $0.minutes >= minutes - band }
        // Swift's sort keeps equal lengths in their order, so the most recent still comes first.
        let longest = noLimit ? fits : fits.sorted { $0.minutes > $1.minutes }
        let pick = close.first(where: \.isShow) ?? close.first ?? longest.first
        return TonightResult(
            pick: pick,
            also: Array(longest.filter { $0.id != pick?.id }.prefix(3)),
            count: fits.count,
            quickest: all.min { $0.minutes < $1.minutes }
        )
    }

    static func label(_ minutes: Int) -> String {
        if minutes >= range.upperBound { return "As long as you like" }
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(minutes) minutes" }
        let start = hours == 1 ? "1 hour" : "\(hours) hours"
        return rest == 0 ? start : "\(start) \(rest) min"
    }
}
