import Foundation

struct UpNextItem: Codable, Identifiable, Sendable {
    var id: String { track.tvId }
    var track: TrackingRecord
    var nextAirDate: String?
    /// How long the next episode is. Older servers don't say.
    var nextRuntime: Int? = nil

    /// Known minutes for the next episode.
    var minutes: Int? { [nextRuntime, track.nextEpisodeRuntime].compactMap { $0 }.first { $0 > 0 } }
}

struct AgendaEpisode: Codable, Identifiable, Sendable, Equatable {
    var id: String { "\(tvId)-\(season)-\(episode)" }
    let tvId: Int
    let title: String
    let posterPath: String?
    let season: Int
    let episode: Int
    let episodeName: String?
    let airDate: String
    let kind: String // "airing" | "returning"
    /// How many episodes land that day, when only the first is sent.
    var dayCount: Int? = nil
}

struct HomeFeed: Codable, Sendable {
    var upNext: [UpNextItem] = []
    var pausedCount = 0
    var thisWeek: [AgendaEpisode] = []
    var recent: [DiaryActivityItem] = []
    var recap: WeekRecap?
    var films: [FavoriteMovieDoc] = []
    var tv: [FavoriteTVDoc] = []

    static let empty = HomeFeed()
}

enum UpNextTrailing: Equatable {
    case mark
    case airs(String)
    case chevron
}

enum HomeFeedLogic {
    static func trailing(for item: UpNextItem, today: Date, calendar: Calendar = .current) -> UpNextTrailing {
        if item.track.status == "rewatching" { return .chevron }
        if ShowProgress.from(track: item.track).next == nil { return .chevron }
        guard let raw = item.nextAirDate, let air = day(raw, calendar) else { return .mark }
        let start = calendar.startOfDay(for: today)
        if air <= start { return .mark }
        return .airs(shortDay(air, today: start, calendar: calendar, tonight: "Tonight"))
    }

    /// "Tonight", "Tomorrow", "Thu 26".
    static func dayLabel(_ airDate: String, today: Date, calendar: Calendar = .current) -> String {
        guard let air = day(airDate, calendar) else { return airDate }
        let start = calendar.startOfDay(for: today)
        let diff = calendar.dateComponents([.day], from: start, to: air).day ?? 0
        if diff == 0 { return "Tonight" }
        if diff == 1 { return "Tomorrow" }
        let f = Date.FormatStyle(timeZone: calendar.timeZone).weekday(.abbreviated)
        let d = calendar.component(.day, from: air)
        if diff < 7 { return "\(air.formatted(f)) \(d)" }
        return air.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day())
    }

    static func isStarter(_ feed: HomeFeed) -> Bool {
        feed.upNext.isEmpty && feed.pausedCount == 0 && feed.thisWeek.isEmpty
            && feed.recent.isEmpty && feed.films.isEmpty && feed.tv.isEmpty
    }

    // MARK: - Dates

    static func day(_ raw: String, _ calendar: Calendar) -> Date? {
        let parts = raw.prefix(10).split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        return calendar.date(from: DateComponents(year: y, month: m, day: d))
    }

    static func key(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func shortDay(_ air: Date, today: Date, calendar: Calendar, tonight: String) -> String {
        let diff = calendar.dateComponents([.day], from: today, to: air).day ?? 0
        if diff <= 0 { return tonight }
        if diff == 1 { return "Tomorrow" }
        if diff < 7 { return "In \(diff) days" }
        return air.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day())
    }
}
