import Foundation

/// How the seats are arranged.
enum SeatOrder: String, CaseIterable, Identifiable, Sendable {
    case calendar, weekdays, longest
    var id: String { rawValue }
    var title: String {
        switch self {
        case .calendar: "Calendar"
        case .weekdays: "Weekdays"
        case .longest: "Longest"
        }
    }
}

/// Every night of this year, and every month since your first, as seats in a house.
struct HouseNights {
    struct Night: Equatable {
        let key: String
        let date: Date
        let minutes: Int
        let future: Bool
    }

    struct Month: Equatable {
        let year: Int
        /// 1 to 12.
        let month: Int
        let minutes: Int
        let future: Bool
    }

    /// More than this in a day is an import, not a night. The server draws the same line.
    static let longestNight = 18 * 60

    /// This year, plus the ends of this week when it runs into another one.
    let nights: [Night]
    /// Whole years, the last sixteen at most.
    let months: [Month]
    let today: Date
    private let names: [String: [String]]
    private let calendar: Calendar
    private let year: Int
    private let monthNumber: Int
    private let week: Range<Date>

    init?(_ house: StatsHouse?, _ calendar: Calendar = .house) {
        guard let house, let todayKey = house.today, let start = house.days?.start, let mins = house.days?.mins,
              let today = Self.date(todayKey, calendar), let first = Self.date(start, calendar)
        else { return nil }
        let now = calendar.dateComponents([.year, .month], from: today)
        guard let year = now.year, let month = now.month, let newYear = calendar.date(from: DateComponents(year: year)),
              let nextYear = calendar.date(from: DateComponents(year: year + 1)),
              // The server's week starts on Monday, wherever you are.
              let monday = calendar.date(byAdding: .day, value: -((calendar.component(.weekday, from: today) + 5) % 7), to: today),
              let nextMonday = calendar.date(byAdding: .day, value: 7, to: monday)
        else { return nil }
        self.calendar = calendar
        self.today = today
        self.year = year
        monthNumber = month
        week = monday..<nextMonday
        names = house.names ?? [:]

        var nights: [Night] = [], date = min(newYear, monday)
        let end = max(nextYear, nextMonday)
        var place = calendar.dateComponents([.day], from: first, to: date).day ?? 0
        while date < end {
            let c = calendar.dateComponents([.year, .month, .day], from: date)
            nights.append(Night(key: String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0), date: date,
                                minutes: mins.indices.contains(place) ? mins[place] : 0, future: calendar.startOfDay(for: date) > today))
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
            place += 1
        }
        self.nights = nights

        let parts = (house.months?.start ?? "").split(separator: "-").compactMap { Int($0) }
        if parts.count == 2, let logged = house.months?.mins {
            let firstMonth = parts[0] * 12 + parts[1] - 1, thisMonth = year * 12 + month - 1
            // shortcut: sixteen years of rows fit, scroll the house if anyone's diary is longer.
            months = (max(parts[0], year - 15) * 12..<(year + 1) * 12).map { index in
                let place = index - firstMonth
                return Month(year: index / 12, month: index % 12 + 1, minutes: logged.indices.contains(place) ? logged[place] : 0, future: index > thisMonth)
            }
        } else {
            months = []
        }
    }

    func includes(_ night: Night, in range: StatsRangeKey) -> Bool {
        switch range {
        case .week: week.contains(night.date)
        case .month: calendar.component(.month, from: night.date) == monthNumber && calendar.component(.year, from: night.date) == year
        case .year: calendar.component(.year, from: night.date) == year
        case .all: false
        }
    }

    func nights(in range: StatsRangeKey) -> [Night] { nights.filter { includes($0, in: range) } }

    /// Monday is 0.
    func weekday(_ night: Night) -> Int { (calendar.component(.weekday, from: night.date) + 5) % 7 }

    /// The longest real night this year: what a fully lit seat means.
    var top: Int { nights.map(\.minutes).filter { $0 <= Self.longestNight }.max() ?? 0 }

    /// 0 to 4, brighter for longer. Nil is an empty seat.
    static func level(_ minutes: Int, top: Int) -> Int? {
        minutes <= 0 ? nil : min(4, minutes * 5 / max(top, 1))
    }

    /// The seat at a place in `SeatPlan.frames`. Nil when a fresh, shorter diary no longer has it.
    func seat(_ place: Int) -> (minutes: Int, future: Bool)? {
        if nights.indices.contains(place) { return (nights[place].minutes, nights[place].future) }
        let month = place - nights.count
        return months.indices.contains(month) ? (months[month].minutes, months[month].future) : nil
    }

    // MARK: - Words

    func reading(seat place: Int) -> (big: String, line: String)? {
        guard seat(place) != nil else { return nil }
        return place < nights.count ? reading(nights[place]) : reading(months[place - nights.count])
    }

    func line(_ range: StatsRangeKey, _ order: SeatOrder) -> String {
        if range == .all {
            guard let first = months.first(where: { $0.minutes > 0 })?.year else { return "in all" }
            let years = Dictionary(grouping: months, by: \.year).mapValues { $0.reduce(0) { $0 + $1.minutes } }
            let best = years.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? first
            return "since \(first). A seat for every month\(years.count > 1 ? "; \(best) was your fullest year" : "")."
        }
        let lit = nights(in: range).filter { $0.minutes > 0 }
        if range != .week, order == .weekdays, !lit.isEmpty {
            var counts = [Int](repeating: 0, count: 7)
            for night in lit { counts[weekday(night)] += 1 }
            let best = counts.indices.max { (counts[$0], -$0) < (counts[$1], -$1) } ?? 0
            // Calendar's own names start on Sunday.
            return "\(calendar.weekdaySymbols[(best + 1) % 7])s are your night: \(counts[best]) of \(lit.count)."
        }
        if range != .week, order == .longest, let longest = lit.filter({ $0.minutes <= Self.longestNight }).max(by: { $0.minutes < $1.minutes }) {
            return "Your longest was \(Self.day(longest.date)): \(StatsPage.length(longest.minutes))."
        }
        let when = switch range {
        case .week: "this week"
        case .month: "in \(today.formatted(.house.month(.wide)))"
        default: "in \(String(year))"
        }
        if lit.isEmpty { return "\(when). A seat for each night." }
        return "\(when), over \(lit.count) \(lit.count == 1 ? "night" : "nights"). A seat for each one."
    }

    func reading(_ night: Night) -> (big: String, line: String) {
        let day = Self.day(night.date) + "."
        if night.minutes > Self.longestNight { return (StatsPage.length(night.minutes), day + " Logged all at once.") }
        let seen = names[night.key] ?? []
        let what: String? = switch seen.count {
        case 0: nil
        case 1: seen[0]
        case 2: "\(seen[0]) and \(seen[1])"
        default: "\(seen[0]), \(seen[1]) and more"
        }
        return (StatsPage.length(night.minutes), what.map { "\(day) \($0)." } ?? day)
    }

    func reading(_ month: Month) -> (big: String, line: String) {
        let name = calendar.standaloneMonthSymbols[month.month - 1]
        return (StatsPage.time(month.minutes), "in \(name) \(String(month.year)).")
    }

    static func day(_ date: Date) -> String { date.formatted(.house.weekday(.wide).day().month(.wide)) }

    static func date(_ key: String, _ calendar: Calendar) -> Date? {
        let parts = key.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
