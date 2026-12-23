import Foundation

/// Where you are with a show.
enum TVHeaderState: Equatable {
    case notStarted(season: Int)
    case premieres(label: String)
    case watching
    case rewatching
    case paused
    case finished(rated: Bool)
}

/// Decisions behind the show page, kept out of the views so they can be tested.
enum TVShowPageLogic {
    static func headerState(
        status: String?,
        showRating: Double,
        seasons: [Int],
        firstAirDate: String?,
        showStatus: String?,
        today: Date,
        calendar: Calendar = .current
    ) -> TVHeaderState {
        switch status {
        case nil:
            if let label = premiereLabel(firstAirDate: firstAirDate, showStatus: showStatus, today: today, calendar: calendar) {
                return .premieres(label: label)
            }
            return .notStarted(season: startSeason(seasons))
        case "rewatching": return .rewatching
        case "paused", "dropped": return .paused
        case "completed": return .finished(rated: showRating > 0)
        default: return .watching
        }
    }

    /// First real season; specials (season 0) never start a show.
    static func startSeason(_ seasons: [Int]) -> Int {
        seasons.filter { $0 > 0 }.min() ?? 1
    }

    static func actions(
        state: TVHeaderState, season: Int, seasonCount: Int, seasonDone: Bool = false, isFavourite: Bool, onWatchlist: Bool
    ) -> [ShowAction] {
        let markSeason: ShowAction = seasonDone ? .unmarkSeason(season) : .markSeason(season)
        let marks = seasonCount > 1 ? [markSeason, .markShow] : [markSeason]
        let favourite = ShowAction.favourite(!isFavourite)
        // Something you're in the middle of can come off the watchlist, but there's no point adding it.
        let off: [ShowAction] = onWatchlist ? [.watchlist(false)] : []
        switch state {
        case .notStarted: return marks + [favourite, .watchlist(!onWatchlist), .share]
        case .premieres: return [favourite, .watchlist(!onWatchlist), .share]
        case .watching: return marks + [.pause, favourite] + off + [.share]
        case .rewatching: return [markSeason, .cancelRewatch, favourite] + off + [.share]
        case .paused: return [.resume] + marks + [favourite] + off + [.share]
        case .finished: return [.startRewatch, markSeason, favourite, .watchlist(!onWatchlist), .share]
        }
    }

    /// The one line under the title: how far you are.
    static func progressLine(
        state: TVHeaderState, watched: Int, total: Int, rewatch: Int, timesCompleted: Int, dropped: Bool, facts: String
    ) -> String {
        let far = total > 0 ? "\(watched) of \(total) episodes" : "\(watched) episodes"
        switch state {
        case .notStarted: return facts
        case .premieres(let label): return label
        case .watching: return "\(far) watched"
        case .paused: return "\(dropped ? "Stopped" : "Paused"), \(far) watched"
        case .rewatching: return "Rewatch \(rewatch), \(far)"
        case .finished:
            let all = "All \(max(watched, total)) episodes watched"
            return timesCompleted > 1 ? "\(all), \(timesCompleted) times" : all
        }
    }

    /// "5 seasons, 2008 to 2013"
    static func factsLine(seasons: Int?, first: String?, last: String?, ended: Bool) -> String {
        let from = first.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
        let to = last.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }
        let years: String? = from.map { ended ? (to == nil || to == $0 ? $0 : "\($0) to \(to!)") : "since \($0)" }
        let count = seasons.map { "\($0) season\($0 == 1 ? "" : "s")" }
        return [count, years].compactMap { $0 }.joined(separator: ", ")
    }

    enum Tap: Equatable {
        case log([TVEpisode])
        /// Already watched: open its log.
        case open
        /// Already ticked in this rewatch: untick it.
        case takeBack
        case notYet
        /// Some earlier season didn't load, so we can't say what "up to here" covers.
        case unknown
    }

    /// What tapping an episode does. `catalog` is nil when an earlier season is missing.
    static func tap(_ ep: TVEpisode, next: EpisodePointer?, catalog: [TVEpisode]?, watched: Set<String>, rewatching: Bool) -> Tap {
        if watched.contains(ep.diaryKey) { return rewatching ? .takeBack : .open }
        guard ep.hasAired else { return .notYet }
        guard isAhead(ep, of: next) else { return .log([ep]) }
        guard let catalog else { return .unknown }
        return .log(EpisodeOrder.upTo(season: ep.season_number ?? 0, episode: ep.episode_number, catalog: catalog, watched: watched))
    }

    /// Specials are never "ahead": they aren't part of the run.
    static func isAhead(_ ep: TVEpisode, of next: EpisodePointer?) -> Bool {
        guard let next, let season = ep.season_number, season > 0 else { return false }
        return (season, ep.episode_number) > (next.season, next.episode)
    }

    private static func premiereLabel(firstAirDate: String?, showStatus: String?, today: Date, calendar: Calendar) -> String? {
        guard let raw = firstAirDate, !raw.isEmpty else {
            return ["Planned", "In Production"].contains(showStatus ?? "") ? "Not aired yet" : nil
        }
        guard let day = HomeFeedLogic.day(raw, calendar), day > calendar.startOfDay(for: today) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return "Premieres \(formatter.string(from: day))"
    }
}
