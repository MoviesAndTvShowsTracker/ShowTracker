import Foundation

/// The next seven days, and what lands on each.
struct WeekModel {
    struct Show: Identifiable, Equatable {
        let tvId: Int
        let title: String
        let posterPath: String?
        let detail: String
        var id: Int { tvId }
    }

    struct Day: Identifiable, Equatable {
        let key: String
        let short: String
        let number: Int
        let title: String
        let shows: [Show]
        var id: String { key }
    }

    let days: [Day]

    init(agenda: [AgendaEpisode], today: Date, calendar: Calendar = .current) {
        let byDay = Dictionary(grouping: agenda) { String($0.airDate.prefix(10)) }
        // Noon, so adding days never trips over a clock change.
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: today) ?? today
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        days = (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: noon) else { return nil }
            let key = HomeFeedLogic.key(date, calendar)
            return Day(
                key: key,
                short: date.formatted(style.weekday(.abbreviated)),
                number: calendar.component(.day, from: date),
                title: offset == 0 ? "Tonight" : offset == 1 ? "Tomorrow" : date.formatted(style.weekday(.wide)),
                shows: Self.shows(byDay[key] ?? [])
            )
        }
    }

    private static func shows(_ episodes: [AgendaEpisode]) -> [Show] {
        var order: [Int] = []
        var byShow: [Int: [AgendaEpisode]] = [:]
        for episode in episodes {
            if byShow[episode.tvId] == nil { order.append(episode.tvId) }
            byShow[episode.tvId, default: []].append(episode)
        }
        return order.compactMap { id in
            guard let all = byShow[id], let first = all.first else { return nil }
            let count = max(all.count, first.dayCount ?? 1)
            let detail = count > 1
                ? "S\(first.season), \(count) episodes"
                : EpisodePointer(season: first.season, episode: first.episode, name: first.episodeName).line
            return Show(tvId: id, title: first.title, posterPath: first.posterPath, detail: detail)
        }
    }
}
