import Foundation

/// One range of your stats, ready to draw.
struct StatsPage {
    struct Genre: Equatable {
        let name: String
        let percent: Int
    }

    let key: StatsRangeKey
    let minutes: Int
    let quiet: Bool
    let since: String
    let genres: [Genre]
    let shows: [StatsTopShow]
    let films: [StatsRangeFilm]

    init(_ key: StatsRangeKey, _ stats: DashboardStats) {
        let range = stats.ranges?[key]
        self.key = key
        minutes = range?.totals?.totalMins ?? 0
        quiet = range?.isQuiet ?? true
        since = Self.since(key, start: range?.start, firstYear: range?.trend?.buckets?.first?.key?.prefix(4).description)
        genres = Self.genres(range)
        shows = Array((range?.topShows ?? []).prefix(3))
        films = range?.films ?? []
    }

    /// Year, or everything when this year has nothing yet.
    static func opening(_ stats: DashboardStats) -> StatsRangeKey { stats.ranges?.year?.isQuiet == false ? .year : .all }

    /// Three logs make a page worth reading.
    static func enough(_ stats: DashboardStats) -> Bool {
        let all = stats.overview
        return (all?.filmPlayCount ?? all?.filmCount ?? 0) + (all?.episodePlayCount ?? all?.episodeCount ?? 0) >= 3
    }

    // MARK: - Words

    static func time(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) \(minutes == 1 ? "minute" : "minutes")" }
        let hours = amount(minutes)
        return "\(hours) \(hours == "1" ? "hour" : "hours")"
    }

    static func short(_ minutes: Int) -> String { minutes < 60 ? "\(minutes) min" : "\(amount(minutes)) h" }

    /// "94 hours", for a headline.
    static func whole(_ minutes: Int) -> String {
        let hours = Int((Double(minutes) / 60).rounded())
        return "\(hours.formatted()) \(hours == 1 ? "hour" : "hours")"
    }

    /// One night: "2 h 5 min".
    static func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return hours == 0 ? "\(rest) min" : rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// Whole hours from ten up, one decimal below.
    private static func amount(_ minutes: Int) -> String {
        let hours = Double(minutes) / 60
        return hours.formatted(.number.precision(.fractionLength(0...(hours >= 9.95 ? 0 : 1))))
    }

    private static func since(_ key: StatsRangeKey, start: String?, firstYear: String?) -> String {
        let date = start.flatMap(StatsDates.date)
        return switch key {
        case .week: date.map { "since \($0.formatted(.dateTime.weekday(.wide)))" } ?? "this week"
        case .month: date.map { "in \($0.formatted(.dateTime.month(.wide)))" } ?? "this month"
        case .year: start.map { "in \($0.prefix(4))" } ?? "this year"
        case .all: firstYear.map { "since \($0)" } ?? "in all"
        }
    }

    // MARK: - Numbers

    /// The server splits TV and films; put them back together by how long you spent on each.
    private static func genres(_ range: StatsRange?) -> [Genre] {
        let tv = Double(range?.totals?.tvMins ?? 0), film = Double(range?.totals?.filmMins ?? 0)
        guard tv + film > 0 else { return [] }
        var shares: [String: Double] = [:]
        for (list, weight) in [(range?.taste?.tv?.genreByEpisodes, tv), (range?.taste?.films?.genreByCount, film)] {
            for genre in list ?? [] { shares[genre.name ?? "", default: 0] += Double(genre.pct ?? 0) * weight / (tv + film) }
        }
        return shares.map { Genre(name: $0.key, percent: Int($0.value.rounded())) }
            .filter { !$0.name.isEmpty && $0.percent > 0 }
            .sorted { ($1.percent, $0.name) < ($0.percent, $1.name) }
            .prefix(5).map { $0 }
    }
}

enum StatsDates {
    static func date(fromKey key: String) -> Date? {
        let parts = key.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.house.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
