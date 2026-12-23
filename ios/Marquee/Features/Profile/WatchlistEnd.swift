import Foundation

/// The night your film watchlist runs out, if you keep this pace.
struct WatchlistEnd {
    static let paces = 1...7

    let end: Date
    let title: String
    let line: String

    init(films: Int, perWeek: Int, now: Date = .now) {
        let days = Int((Double(films) / Double(max(perWeek, 1)) * 7).rounded(.up))
        end = Calendar.house.date(byAdding: .day, value: days, to: now) ?? now
        let sameYear = Calendar.house.isDate(end, equalTo: now, toGranularity: .year)
        // The date stays on one line.
        let date = end.formatted(sameYear ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year()).replacing(" ", with: "\u{00A0}")
        title = "Your watchlist ends on \(date)"
        line = "\(films.formatted()) \(films == 1 ? "film" : "films"), \(CountWord.of(perWeek)) a week."
    }

    static func films(in entries: [LibraryEntry]) -> [LibraryEntry] {
        entries.filter { $0.kind == .movie && $0.lists.contains(.watchlist) && !$0.lists.contains(.watched) }
    }
}

/// What you were watching on this night in earlier years.
enum OtherYears {
    /// Yesterday's answer is no use today, so anything for another date is dropped.
    static func items(_ then: [StatsOtherYear]?, now: Date = .now) -> [StatsOtherYear] {
        let c = Calendar.house.dateComponents([.month, .day], from: now)
        let tonight = String(format: "%02d-%02d", c.month ?? 0, c.day ?? 0)
        return (then ?? []).filter { $0.date?.hasSuffix(tonight) == true && $0.title?.isEmpty == false }
    }

    static func line(now: Date = .now) -> (StatsOtherYear) -> String {
        let year = Calendar.house.component(.year, from: now)
        return { item in
            let ago = year - (Int(item.date?.prefix(4) ?? "") ?? year), episodes = item.episodes ?? 0, mins = item.mins ?? 0
            let what: String? = episodes > 1 ? "\(episodes) episodes in a row." : episodes == 1 ? "1 episode." : mins > 0 ? "\(StatsPage.length(mins))." : nil
            return ["\(ago) \(ago == 1 ? "year" : "years") ago.", what].compactMap { $0 }.joined(separator: " ")
        }
    }
}
