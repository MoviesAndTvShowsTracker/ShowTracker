import Foundation

/// One month of the diary, laid out as a calendar in the phone's own time zone.
struct MonthModel {
    struct Day {
        let number: Int
        /// The last thing you watched that day.
        let posterPath: String?
        let count: Int
        let isFuture: Bool
    }

    /// A film, or every episode of one show that day.
    struct Row: Identifiable {
        let id: String
        let logs: [DiaryActivityItem]
        var first: DiaryActivityItem { logs[0] }
        var title: String { first.title ?? "Untitled" }
        var detail: String { logs.count == 1 ? first.line : "\(logs.count) episodes" }
    }

    let start: Date
    let leadingBlanks: Int
    let days: [Day]
    private let logs: [Int: [DiaryActivityItem]]

    init(month: Date, items: [DiaryActivityItem], today: Date, calendar: Calendar) {
        let span = calendar.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 0)
        start = span.start
        leadingBlanks = (calendar.component(.weekday, from: span.start) - calendar.firstWeekday + 7) % 7
        let dated = items.compactMap { item in item.date.map { (date: $0, item: item) } }
            .filter { $0.date >= span.start && $0.date < span.end }
            .sorted { $0.date > $1.date }
        let logs = Dictionary(grouping: dated) { calendar.component(.day, from: $0.date) }.mapValues { $0.map(\.item) }
        self.logs = logs
        let endOfToday = calendar.dateInterval(of: .day, for: today)?.end ?? today
        days = (calendar.range(of: .day, in: .month, for: month) ?? 1..<1).map { number in
            let day = calendar.date(byAdding: .day, value: number - 1, to: span.start) ?? span.start
            return Day(number: number, posterPath: logs[number]?.lazy.compactMap(\.posterPath).first, count: logs[number]?.count ?? 0,
                       isFuture: day >= endOfToday)
        }
    }

    var newestDay: Int? { logs.keys.max() }

    func date(_ day: Int, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: start) ?? start
    }

    /// Newest first. Several episodes of one show share a row.
    func rows(on day: Int) -> [Row] {
        var order: [String] = []
        var found: [String: [DiaryActivityItem]] = [:]
        for item in logs[day] ?? [] {
            let key = item.isFilm ? "film-\(item.id)" : "show-\(item.mediaId ?? item.id)"
            if found[key] == nil { order.append(key) }
            found[key, default: []].append(item)
        }
        return order.map { Row(id: $0, logs: found[$0]!) }
    }
}
