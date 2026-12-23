import Foundation

/// One range of your stats, ready to draw.
struct StatsPage {
    struct Bar: Equatable {
        let label: String
        /// The label said in full: "January", "the 1st to 7th".
        let name: String
        let mins: Int
    }

    struct Genre: Equatable {
        let name: String
        let percent: Int
    }

    let key: StatsRangeKey
    let minutes: Int
    let quiet: Bool
    let since: String
    let bars: [Bar]
    let genres: [Genre]
    let takes: [StatsHotTake]
    let shows: [StatsTopShow]
    let films: [StatsRangeFilm]
    /// How many of each half seat, from 0.5 to 5. All time.
    let ratings: [Int]

    var tallest: Int? { bars.indices.filter { bars[$0].mins > 0 }.max { bars[$0].mins < bars[$1].mins } }

    var average: Double? {
        let count = ratings.reduce(0, +)
        return count == 0 ? nil : Double(zip(ratings, 1...).map { $0 * $1 }.reduce(0, +)) / Double(count) / 2
    }

    init(_ key: StatsRangeKey, _ stats: DashboardStats) {
        let range = stats.ranges?[key]
        let buckets = range?.trend?.buckets ?? []
        self.key = key
        minutes = range?.totals?.totalMins ?? 0
        quiet = range?.isQuiet ?? true
        since = Self.since(key, start: range?.start, firstYear: buckets.first?.key?.prefix(4).description)
        bars = Self.bars(buckets, unit: range?.trend?.unit, grouped: key == .month)
        genres = Self.genres(range)
        takes = Array((range?.hotTakes ?? []).prefix(3))
        shows = Array((range?.topShows ?? []).prefix(3))
        films = range?.films ?? []
        var counts = [Int](repeating: 0, count: 10)
        for bucket in (stats.films?.ratingDistribution ?? []) + (stats.tv?.ratingDistribution ?? []) {
            let seat = Int(((bucket.stars ?? 0) * 2).rounded())
            if (1...10).contains(seat) { counts[seat - 1] += bucket.count ?? 0 }
        }
        ratings = counts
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

    private static func bars(_ buckets: [StatsRangeBucket], unit: String?, grouped: Bool) -> [Bar] {
        if grouped {
            // Thirty-one bars are too thin to tap, so a month reads as weeks.
            return stride(from: 0, to: buckets.count, by: 7).map { first in
                let days = buckets[first..<min(first + 7, buckets.count)]
                let label = days.count == 1 ? "\(first + 1)" : "\(first + 1)–\(first + days.count)"
                return Bar(label: label, name: label, mins: days.reduce(0) { $0 + $1.totalMins })
            }
        }
        // shortcut: only the last 16 years fit, scroll the chart if anyone's diary is longer.
        return buckets.suffix(unit == "year" ? 16 : 31).map { bucket in
            let key = bucket.key ?? "", label = bucket.label ?? ""
            return switch unit {
            case "month": Bar(label: String(label.prefix(1)), name: StatsDates.date(fromKey: key + "-01")?.formatted(.dateTime.month(.wide)) ?? label, mins: bucket.totalMins)
            case "year": Bar(label: label, name: key, mins: bucket.totalMins)
            default: Bar(label: String(label.prefix(1)), name: StatsDates.date(fromKey: key)?.formatted(.dateTime.weekday(.wide)) ?? label, mins: bucket.totalMins)
            }
        }
    }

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
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
