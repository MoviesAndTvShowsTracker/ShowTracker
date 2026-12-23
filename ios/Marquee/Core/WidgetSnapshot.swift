import Foundation

/// What the widgets show. Shared with the widget, which can't reach the diary itself.
struct WidgetSnapshot: Codable, Equatable, Sendable {
    struct UpNext: Codable, Equatable, Sendable {
        let tvId: Int
        let title: String
        /// "S2 E3, 9:00 A.M."
        let line: String

        var url: URL { URL(string: "marquee://show/\(tvId)")! }
    }

    /// A day something new lands.
    struct Day: Codable, Equatable, Sendable {
        /// "2026-11-26"
        let key: String
        let show: String
        let line: String
        /// Other shows the same day.
        let others: Int
    }

    struct Watched: Codable, Equatable, Sendable {
        let minutes: Int
        let films: Int
        let episodes: Int

        var time: String {
            guard minutes >= 60 else { return "\(minutes) min" }
            return "\((Double(minutes) / 60).formatted(.number.precision(.fractionLength(0...1)))) h"
        }

        var detail: String {
            let parts = [(films, "film"), (episodes, "episode")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
            return parts.isEmpty ? "Nothing yet" : parts.joined(separator: ", ")
        }
    }

    /// One square of the strip.
    struct Square: Identifiable, Equatable {
        let id: String
        let letter: String
        let name: String
        let number: Int
        let lands: Bool
    }

    static let homeURL = URL(string: "marquee://home")!
    static let statsURL = URL(string: "marquee://stats")!

    let upNext: UpNext?
    let week: [Day]
    let watched: Watched?
    let streak: Int
    let updatedAt: Date

    /// Nothing a person would see is different.
    func looksLike(_ other: WidgetSnapshot, calendar: Calendar = .current) -> Bool {
        upNext == other.upNext && week == other.week && watched == other.watched && streak == other.streak
            && calendar.isDate(updatedAt, inSameDayAs: other.updatedAt)
    }

    // MARK: - As the days pass

    /// The seven days from `date`.
    func days(from date: Date, calendar: Calendar = .current) -> [Square] {
        let landing = Set(week.map(\.key))
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: Self.noon(date, calendar)) else { return nil }
            let key = Self.key(day, calendar)
            return Square(id: key, letter: day.formatted(style.weekday(.narrow)), name: day.formatted(style.weekday(.wide)),
                          number: calendar.component(.day, from: day), lands: landing.contains(key))
        }
    }

    /// "Thursday: The Pitt, S2 E3", the first thing to land in the seven days from `date`.
    func next(from date: Date, calendar: Calendar = .current) -> String? {
        let days = days(from: date, calendar: calendar)
        guard let at = days.firstIndex(where: \.lands), let day = week.first(where: { $0.key == days[at].id }) else { return nil }
        let when = at == 0 ? "Tonight" : at == 1 ? "Tomorrow" : days[at].name
        return "\(when): \(day.show), \(day.line)" + (day.others > 0 ? " and \(day.others) more" : "")
    }

    /// A streak can only be vouched for on the day it was counted and the next.
    func streak(on date: Date, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: updatedAt), to: calendar.startOfDay(for: date)).day ?? 0
        return days <= 1 ? streak : 0
    }

    /// Weeks start on Monday, as they do in Stats. Nil once the week it was counted in is over.
    func watched(on date: Date, calendar: Calendar = .current) -> Watched? {
        var calendar = calendar
        calendar.firstWeekday = 2
        return calendar.isDate(date, equalTo: updatedAt, toGranularity: .weekOfYear) ? watched : nil
    }

    private static func noon(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
