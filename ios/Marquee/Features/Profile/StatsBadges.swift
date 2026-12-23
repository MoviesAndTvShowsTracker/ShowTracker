import Foundation

struct DiaryBadge: Identifiable {
    enum Kind: String { case tv = "TV", film = "Films", habit = "Habits" }

    let id: String
    let title: String
    let detail: String
    let kind: Kind
    let current: Int
    let target: Int

    var earned: Bool { current >= target }
    var progress: Double {
        guard target > 0 else { return 0 }
        return min(1, max(0, Double(current) / Double(target)))
    }

    private var isHours: Bool { id.hasSuffix("h") }

    /// The number on the back of the seat.
    var mark: String { isHours ? "\(target / 60)h" : target >= 1000 ? "\(target / 1000)k" : "\(target)" }

    /// "21 of 30 days. 9 to go."
    var left: String {
        let (done, all) = counted
        return "\(soFar) \((all - done).formatted()) to go."
    }

    /// "21 of 30 days."
    var soFar: String { "\(counted.done.formatted()) of \(counted.all.formatted()) \(unit)." }

    /// "9 days from your next badge"
    var away: String {
        let (done, all) = counted, gap = all - done
        let unit = id == "binge" ? "titles" : unit
        return "\(gap.formatted()) \(gap == 1 ? String(unit.dropLast()) : unit) from your next badge"
    }

    private var counted: (done: Int, all: Int) {
        let size = isHours ? 60 : 1
        return (max(0, current) / size, target / size)
    }

    private var unit: String {
        switch id {
        case _ where isHours: "hours"
        case "show-critic", "critic": "ratings"
        case "binge": "in a day"
        case _ where id.hasPrefix("ep-"): "episodes"
        case _ where id.hasPrefix("finish-"): "shows"
        case _ where id.hasPrefix("streak-"): "days"
        default: "films"
        }
    }
}

enum BadgeCatalog {
    static func badges(from stats: DashboardStats?) -> [DiaryBadge] {
        let o = stats?.overview
        let lib = stats?.library
        let films = stats?.films
        let activity = stats?.activity
        let binge = stats?.funFacts?.biggestBinge
        let filmRatings = stats?.ratings?.films?.count ?? 0
        let showRatings = stats?.ratings?.shows?.count ?? 0

        let episodes = o?.episodeCount ?? 0
        let filmCount = o?.filmCount ?? films?.count ?? 0
        let tvMins = o?.tvMins ?? 0
        let filmMins = o?.filmMins ?? 0
        let finished = lib?.finished ?? 0
        let streakBest = max(activity?.streak ?? 0, activity?.longestStreak ?? 0)
        let bingeCount = binge?.count ?? 0

        return [
            DiaryBadge(id: "ep-1", title: "Lights down", detail: "First episode", kind: .tv, current: episodes, target: 1),
            DiaryBadge(id: "ep-100", title: "Hundredth seat", detail: "100 episodes", kind: .tv, current: episodes, target: 100),
            DiaryBadge(id: "ep-500", title: "Season regular", detail: "500 episodes", kind: .tv, current: episodes, target: 500),
            DiaryBadge(id: "ep-1000", title: "Marathon member", detail: "1,000 episodes", kind: .tv, current: episodes, target: 1000),
            DiaryBadge(id: "finish-1", title: "Series closed", detail: "Finish a show", kind: .tv, current: finished, target: 1),
            DiaryBadge(id: "finish-10", title: "Ten finales", detail: "10 shows finished", kind: .tv, current: finished, target: 10),
            DiaryBadge(id: "tv-24h", title: "A day of TV", detail: "24 hours of episodes", kind: .tv, current: tvMins, target: 24 * 60),
            DiaryBadge(id: "tv-100h", title: "TV resident", detail: "100 hours of episodes", kind: .tv, current: tvMins, target: 100 * 60),
            DiaryBadge(id: "show-critic", title: "Series critic", detail: "Rate 5 shows", kind: .tv, current: showRatings, target: 5),

            DiaryBadge(id: "film-1", title: "First screening", detail: "First film", kind: .film, current: filmCount, target: 1),
            DiaryBadge(id: "film-25", title: "Short stack", detail: "25 films", kind: .film, current: filmCount, target: 25),
            DiaryBadge(id: "film-50", title: "Half century", detail: "50 films", kind: .film, current: filmCount, target: 50),
            DiaryBadge(id: "film-100", title: "Century club", detail: "100 films", kind: .film, current: filmCount, target: 100),
            DiaryBadge(id: "film-24h", title: "A day of films", detail: "24 hours of films", kind: .film, current: filmMins, target: 24 * 60),
            DiaryBadge(id: "film-100h", title: "Cinema regular", detail: "100 hours of films", kind: .film, current: filmMins, target: 100 * 60),
            DiaryBadge(id: "critic", title: "House critic", detail: "Rate 10 films", kind: .film, current: filmRatings, target: 10),

            DiaryBadge(id: "streak-7", title: "Week in a row", detail: "7-day streak", kind: .habit, current: streakBest, target: 7),
            DiaryBadge(id: "streak-30", title: "Month in the dark", detail: "30-day streak", kind: .habit, current: streakBest, target: 30),
            DiaryBadge(id: "binge", title: "One more", detail: "5 titles in a day", kind: .habit, current: bingeCount, target: 5),
        ]
    }

    /// The unfinished badge you're nearest to.
    static func next(_ badges: [DiaryBadge]) -> DiaryBadge? {
        badges.filter { !$0.earned && $0.progress > 0 }.max { $0.progress < $1.progress }
    }

    static let seenKey = "badges.seen"

    /// Badges earned since Badges was last opened. Asking marks them seen.
    static func takeNew(_ badges: [DiaryBadge], _ defaults: UserDefaults = .standard) -> Set<String> {
        let earned = Set(badges.filter(\.earned).map(\.id))
        let seen = Set(defaults.stringArray(forKey: seenKey) ?? [])
        defaults.set(Array(seen.union(earned)), forKey: seenKey)
        return earned.subtracting(seen)
    }
}
