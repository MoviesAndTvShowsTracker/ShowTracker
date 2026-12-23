import Foundation

/// Everything on your page, worked out from the library and your stats. Nothing shows as a zero.
struct ProfileModel {
    let headline: String
    let detail: String?
    /// Your favourites as a hand of cards, red round to purple. Ones whose colour isn't known yet come last.
    let hand: [Card]
    /// The favourite you added last: the card in the middle to start with.
    let newest: String?
    /// The year your diary starts.
    let since: Int?
    /// "94 hours in the house this year", or nil with nothing watched.
    let door: String?

    struct Card: Equatable, Identifiable {
        let entry: LibraryEntry
        let colour: UInt32?
        var id: String { entry.key }
    }

    init(stats: DashboardStats?, entries: [LibraryEntry], colours: [String: UInt32]) {
        let loved = Self.coloured(entries)
        newest = loved.first?.key
        hand = loved.enumerated().map { place, entry in
            let colour = entry.posterPath.flatMap { colours[$0] }
            return (colour.map(PosterColour.sortKey) ?? .infinity, place, Card(entry: entry, colour: colour))
        }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
        since = stats?.house?.months?.start.flatMap { Int($0.prefix(4)) }

        let year = stats?.year?.totalMins ?? 0, all = stats?.overview?.totalMins ?? 0
        door = year >= 30 ? "\(StatsPage.whole(year)) in the house this year" : all >= 30 ? "\(StatsPage.whole(all)) in the house so far" : nil

        headline = stats?.tasteHeadline ?? (entries.isEmpty ? "You’re just getting started" : "Your diary so far")
        let shows = stats?.library?.totalTracked ?? 0
        if headline == "You finish what you start", shows > 0 {
            detail = "You've seen \(stats?.library?.finished ?? 0) of your \(shows) shows to the end."
        } else {
            let episodes = stats?.overview?.episodeCount ?? 0, films = stats?.overview?.filmCount ?? 0
            let parts = [episodes > 0 ? "\(episodes.formatted()) \(episodes == 1 ? "episode" : "episodes")" : nil,
                         films > 0 ? "\(films.formatted()) \(films == 1 ? "film" : "films")" : nil].compactMap { $0 }
            detail = parts.isEmpty ? nil : parts.joined(separator: " and ") + " so far."
        }
    }

    /// First and last name, or nil when there's neither.
    static func name(_ profile: UserProfile?, _ session: AuthSession?) -> String? {
        let parts = [profile?.firstName ?? session?.firstName, profile?.lastName].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// The hand, newest first. More than 44 and each stripe of the ribbon is too thin to read as a colour.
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
}
