import CoreGraphics
import Foundation

/// Hours so far, day by day: this year against last.
struct YearRace {
    /// Hours up to and including each day. `mine` stops today; `last` runs the whole year.
    let mine: [Double]
    let last: [Double]
    private let leftOut: Bool
    private let newYear: Date

    var today: Int { mine.count - 1 }
    /// The top of the chart.
    var most: Double { max(mine.last ?? 0, last.last ?? 0) }

    /// Needs a last year to run against, and a week of this one.
    init?(_ house: StatsHouse?) {
        guard let start = house?.days?.start, let mins = house?.days?.mins, let year = Int(start.prefix(4)),
              let first = Calendar.house.date(from: DateComponents(year: year)), let newYear = Calendar.house.date(from: DateComponents(year: year + 1)),
              let length = Calendar.house.dateComponents([.day], from: first, to: newYear).day, mins.count >= length + 7
        else { return nil }
        // An import dated to one day would be a cliff, not a year of watching.
        let real = mins.map { $0 > HouseNights.longestNight ? 0 : $0 }
        func hours(_ days: ArraySlice<Int>) -> [Double] {
            var total = 0
            return days.map { total += $0; return Double(total) / 60 }
        }
        last = hours(real[..<length])
        mine = hours(real[length...])
        leftOut = real != mins
        self.newYear = newYear
        guard (last.last ?? 0) >= 1, (mine.last ?? 0) > 0 else { return nil }
    }

    func words(_ day: Int) -> (title: String, line: String) {
        let day = min(max(day, 0), today)
        let now = mine[day], then = last[min(day, last.count - 1)]
        let gap = Int(abs(now - then).rounded())
        let title = gap == 0 ? "Neck and neck with last year" : "\(gap.formatted()) \(gap == 1 ? "hour" : "hours") \(now > then ? "ahead of" : "behind") last year"
        let date = Calendar.house.date(byAdding: .day, value: day, to: newYear) ?? newYear
        let when = day == today ? "Today" : date.formatted(.dateTime.day().month(.wide))
        let line = "\(when): \(StatsPage.whole(Int(now * 60))), against \(Int(then.rounded()).formatted()) by then last year."
        return (title, leftOut && day == today ? line + " Days logged all at once are left out." : line)
    }
}

/// Everything you rated, piled up by how far you are from everyone else.
struct TheRoom {
    struct Seat: Identifiable {
        let entry: LibraryEntry
        /// Out of five.
        let mine: Double
        let everyone: Double
        /// -7 (much less than everyone) to 7 (much more). A step is a fifth of a star.
        let column: Int
        /// 0 sits on the floor.
        let row: Int
        var id: String { entry.key }
    }

    static let edge = 7
    private static let most = 90

    let seats: [Seat]
    let title: String
    let line: String
    let deepest: Int
    /// Where you disagree most: the one shown first.
    let boldest: Int

    init?(_ entries: [LibraryEntry], everyone: [String: Double]?) {
        let rated = entries.compactMap { entry -> (LibraryEntry, Double, Double)? in
            guard let mine = entry.rating, mine > 0, let theirs = everyone?[entry.key], theirs > 0 else { return nil }
            return (entry, Double(mine) / 2, theirs / 2)
        }
        guard rated.count >= 5 else { return nil }
        let average = rated.reduce(0) { $0 + $1.1 - $1.2 } / Double(rated.count)
        title = abs(average) < 0.1 ? "You agree with the room" : average > 0 ? "You're kinder than the room" : "You're tougher than the room"
        line = rated.count > Self.most ? "The last \(Self.most) you rated, against everyone else." : "Everything you've rated, against everyone else."

        var heights: [Int: Int] = [:]
        let seats = rated.prefix(Self.most).map { entry, mine, theirs in
            let column = min(Self.edge, max(-Self.edge, Int(((mine - theirs) / 0.2).rounded())))
            defer { heights[column, default: 0] += 1 }
            return Seat(entry: entry, mine: mine, everyone: theirs, column: column, row: heights[column, default: 0])
        }
        self.seats = seats
        deepest = heights.values.max() ?? 1
        boldest = seats.indices.max { abs(seats[$0].mine - seats[$0].everyone) < abs(seats[$1].mine - seats[$1].everyone) } ?? 0
    }
}

/// How much of each year went to each genre.
struct TasteYears {
    struct Slice: Equatable {
        let top: Double
        let bottom: Double
    }

    let years: [StatsGenreYear]
    /// Biggest overall first.
    let genres: [String]
    /// The one with the most to say: furthest from where it peaked, or the biggest.
    let first: String

    /// Three years with something in them make a story.
    init?(_ rows: [StatsGenreYear]?) {
        let rows = Array((rows ?? []).suffix(16))
        guard rows.filter({ ($0.mins ?? 0) > 0 }).count >= 3 else { return nil }
        years = rows
        var totals: [String: Int] = [:]
        for row in rows { for (name, mins) in row.by ?? [:] { totals[name, default: 0] += mins } }
        genres = totals.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        guard let biggest = genres.first else { return nil }
        first = biggest
    }

    func share(_ genre: String, _ index: Int) -> Double {
        let row = years[index], all = row.mins ?? 0
        return all > 0 ? Double(row.by?[genre] ?? 0) / Double(all) : 0
    }

    func title(_ genre: String) -> String {
        let shares = years.indices.map { share(genre, $0) }
        let peak = shares.indices.max { shares[$0] < shares[$1] } ?? 0
        guard peak == years.count - 1 else { return "Your \(genre.lowercased()) years peaked in \(String(years[peak].year ?? 0))" }
        return "\(genre) has never been bigger: \(Int((shares[peak] * 100).rounded()))% this year"
    }

    /// One band per genre, a slice for each year, stacked round the middle. A busy year is thicker.
    func bands(height: Double) -> [[Slice]] {
        let most = Double(years.compactMap(\.mins).max() ?? 1)
        var bands = genres.map { _ in [Slice]() }
        for year in years {
            let named = Double(genres.reduce(0) { $0 + (year.by?[$1] ?? 0) })
            let thick = named > 0 ? height * (0.4 + 0.6 * Double(year.mins ?? 0) / max(most, 1)) : 0
            var top = (height - thick) / 2
            for (index, genre) in genres.enumerated() {
                let bottom = top + (named > 0 ? thick * Double(year.by?[genre] ?? 0) / named : 0)
                bands[index].append(Slice(top: top, bottom: bottom))
                top = bottom
            }
        }
        return bands
    }
}

/// Shows you stopped part way, and how far you got.
struct WalkOuts {
    let shows: [LibraryEntry]
    let title: String

    init?(_ entries: [LibraryEntry]) {
        let left = entries.filter { $0.kind == .tv && $0.lists.contains(.paused) && ($0.watched ?? 0) > 0 && ($0.aired ?? 0) > ($0.watched ?? 0) }
        guard left.count >= 3 else { return nil }
        shows = Array(left.prefix(6))
        let seen = left.compactMap(\.watched).sorted()
        let usual = seen[(seen.count - 1) / 2]
        title = "You usually leave after \(CountWord.of(usual)) \(usual == 1 ? "episode" : "episodes")"
    }

    /// Up to 24 seats a show; longer ones share. Never all lit or all dark: you started, and you left.
    static func seats(seen: Int, of all: Int) -> (lit: Int, all: Int) {
        guard all > 24 else { return (seen, all) }
        return (min(23, max(1, Int((Double(seen) / Double(all) * 24).rounded()))), 24)
    }
}

/// Everything you've ever watched, one after another.
struct BackToBack {
    let big: String
    let line: String

    init?(minutes: Int, now: Date = .now) {
        guard minutes >= 60 else { return nil }
        let days = minutes / 1440, end = now.addingTimeInterval(Double(minutes) * 60)
        big = days >= 2 ? "\(days.formatted()) days" : StatsPage.whole(minutes)
        let sameYear = Calendar.house.isDate(end, equalTo: now, toGranularity: .year)
        let day = sameYear ? HouseNights.day(end) : end.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        line = "That's everything you've ever watched, back to back. Press play now and you'd stand up on \(day)."
    }
}

/// "one" to "nine", then figures.
enum CountWord {
    private static let words = ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    static func of(_ count: Int) -> String { words.indices.contains(count) ? words[count] : count.formatted() }
}
