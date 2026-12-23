import Foundation

/// Everything on your page, worked out from the library and your stats. Nothing shows as a zero.
struct ProfileModel {
    let headline: String
    let detail: String?
    let fan: [LibraryEntry]
    let ribbon: [UInt32]
    let hours: Int
    /// Hours cover this year, or everything when this year has none yet.
    let thisYear: Bool
    let tvShare: Double
    let tvHours: Int
    let filmHours: Int
    let streak: Int
    let finished: Int

    var hasHours: Bool { hours > 0 }
    var counts: [(value: Int, label: String)] {
        [(streak, "day streak"), (finished, finished == 1 ? "show finished" : "shows finished")].filter { $0.value > 0 }
    }

    init(stats: DashboardStats?, entries: [LibraryEntry], colours: [String: UInt32]) {
        let (loved, best) = Self.favourites(entries)
        fan = Array((loved + best).prefix(5))
        ribbon = Self.coloured(entries)
            .compactMap { $0.posterPath.flatMap { colours[$0] } }
            .map { (PosterColour.sortKey($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)

        thisYear = (stats?.year?.totalMins ?? 0) >= 30
        let total = thisYear ? stats?.year?.totalMins : stats?.overview?.totalMins
        let tv = (thisYear ? stats?.year?.tvMins : stats?.overview?.tvMins) ?? 0
        let film = (thisYear ? stats?.year?.filmMins : stats?.overview?.filmMins) ?? 0
        hours = Self.hours(total ?? 0)
        tvHours = Self.hours(tv)
        filmHours = Self.hours(film)
        tvShare = tv + film > 0 ? Double(tv) / Double(tv + film) : 0
        streak = stats?.activity?.streak ?? 0
        finished = stats?.library?.finished ?? 0

        headline = stats?.tasteHeadline ?? (entries.isEmpty ? "You’re just getting started" : "Your diary so far")
        let shows = stats?.library?.totalTracked ?? 0
        if headline == "You finish what you start", shows > 0 {
            detail = "You've seen \(finished) of your \(shows) shows to the end."
        } else {
            let episodes = stats?.overview?.episodeCount ?? 0, films = stats?.overview?.filmCount ?? 0
            let parts = [episodes > 0 ? "\(episodes.formatted()) \(episodes == 1 ? "episode" : "episodes")" : nil,
                         films > 0 ? "\(films.formatted()) \(films == 1 ? "film" : "films")" : nil].compactMap { $0 }
            detail = parts.isEmpty ? nil : parts.joined(separator: " and ") + " so far."
        }
    }

    /// The posters the ribbon is made of. More than 44 and each stripe is too thin to read as a colour.
    static func coloured(_ entries: [LibraryEntry]) -> [LibraryEntry] {
        let (loved, best) = favourites(entries)
        return Array((loved.count >= 12 ? loved : loved + best).prefix(44))
    }

    /// Hearts, newest first, then your best rated of what you've seen.
    private static func favourites(_ entries: [LibraryEntry]) -> (loved: [LibraryEntry], best: [LibraryEntry]) {
        let pictured = entries.filter { $0.posterPath?.isEmpty == false }
        let best = pictured.filter { !$0.lists.contains(.favourites) && ($0.rating ?? 0) >= 7 && $0.lists != [.watchlist] }
        return (pictured.filter { $0.lists.contains(.favourites) }, best.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) })
    }

    private static func hours(_ minutes: Int) -> Int { Int((Double(minutes) / 60).rounded()) }
}
