import Foundation

enum UITestingFixtures {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
            || ProcessInfo.processInfo.environment["MARQUEE_UI_TESTING"] == "1"
    }

    /// `-previewMovieDetail=27205` opens that film detail (requires `-uiTesting`).
    static var previewMovieId: Int? {
        intArgument(prefix: "-previewMovieDetail=")
    }

    /// `-previewLogSheet=film|episode|edit` opens the log details sheet with sample content
    /// (requires `-uiTesting`; DEBUG screenshots).
    static var previewLogSheet: String? {
        guard let raw = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-previewLogSheet=") }) else {
            return nil
        }
        return String(raw.dropFirst("-previewLogSheet=".count))
    }

    /// `-previewTVDetail=1396` opens that show detail (requires `-uiTesting`).
    static var previewTVId: Int? {
        intArgument(prefix: "-previewTVDetail=")
    }

    /// `-previewPerson=1` opens that person's page (requires `-uiTesting`).
    static var previewPersonId: Int? {
        intArgument(prefix: "-previewPerson=")
    }

    /// `-previewViaSearch` wraps the preview detail under a searchable nav stack
    /// so chrome inherits the same safe-area quirks as Search → movie/TV.
    /// `-startTab=home|library|diary|search|you|stats|badges|welcome|starter|import` opens that screen (DEBUG screenshots).
    /// `-emptyDiary` shows Home and You as a brand-new user sees them (DEBUG screenshots).
    static var emptyDiary: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-emptyDiary")
        #else
        false
        #endif
    }

    static var startTab: String? {
        #if DEBUG || PERF
        guard let raw = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-startTab=") }) else {
            return nil
        }
        return String(raw.dropFirst("-startTab=".count))
        #else
        return nil
        #endif
    }

    static var previewViaSearch: Bool {
        ProcessInfo.processInfo.arguments.contains("-previewViaSearch")
    }

    private static func intArgument(prefix: String) -> Int? {
        guard let raw = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix(prefix) }) else {
            return nil
        }
        return Int(raw.dropFirst(prefix.count))
    }

    static let continueItems: [TrackingRecord] = [
        TrackingRecord(
            tvId: "1396",
            status: "watching",
            tvTitle: "Breaking Bad",
            tvPosterImage: "/ggFHVNu6YYI5L9pCfOacjizRGt.jpg",
            tvPost: nil,
            rating: nil,
            nextSeason: 2,
            nextEpisode: 4,
            nextEpisodeName: "Down",
            lastSeason: 2,
            lastEpisode: 3,
            watchedEpisodeCount: 16,
            totalEpisodes: 62,
            airedEpisodeCount: 62
        ),
        TrackingRecord(
            tvId: "66732",
            status: "watching",
            tvTitle: "Stranger Things",
            tvPosterImage: "/49WJfeN0moxb9IPfGn8AIqMGskD.jpg",
            tvPost: nil,
            rating: nil,
            nextSeason: 4,
            nextEpisode: 2,
            nextEpisodeName: "Vecna's Curse",
            lastSeason: 4,
            lastEpisode: 1,
            watchedEpisodeCount: 26,
            totalEpisodes: 34,
            airedEpisodeCount: 34
        ),
        TrackingRecord(
            tvId: "94997",
            status: "watching",
            tvTitle: "House of the Dragon",
            tvPosterImage: "/z2yahl2uefxDCl0nogcRBstwruJ.jpg",
            tvPost: nil,
            rating: nil,
            nextSeason: 1,
            nextEpisode: 6,
            nextEpisodeName: "The Princess and the Queen",
            lastSeason: 1,
            lastEpisode: 5,
            watchedEpisodeCount: 5,
            totalEpisodes: 10,
            airedEpisodeCount: 10
        ),
        TrackingRecord(tvId: "1398", status: "watching", tvTitle: "The Sopranos", nextSeason: 6, nextEpisode: 20, watchedEpisodeCount: 84, totalEpisodes: 86, airedEpisodeCount: 86),
        TrackingRecord(tvId: "1438", status: "watching", tvTitle: "The Wire", nextSeason: 1, nextEpisode: 3, watchedEpisodeCount: 2, totalEpisodes: 60, airedEpisodeCount: 60),
    ]

    /// A whole import in a few seconds, for pictures. `-importStep=done` stops at the end, a number part way.
    @MainActor static let importModel: ImportModel = {
        let step = intArgument(prefix: "-importStep=") ?? 100
        ResponseCache.store(true, key: "import.following")
        let done = ImportJob.Summary(titles: 1248, minutes: 253_140, earliestYear: 2017, unmatched: ["Gone Show", "The Lost Pilot"], shortened: 3)
        return ImportModel(server: ImportServer(
            status: { ImportJob(status: step >= 100 ? "completed" : "processing", errorMessage: nil, progress: .init(phase: nil, done: step, total: 100, titles: step * 12), summary: done, source: "letterboxd") },
            send: { _, _ in nil }
        ), onDone: {})
    }()

    /// Before a file is chosen. `-importFrom=trakt` opens that app's steps.
    @MainActor static let importStart = ImportModel(server: ImportServer(status: { nil }, send: { _, _ in nil }), onDone: {})
    static var importFrom: ImportSource? {
        ProcessInfo.processInfo.arguments.first { $0.hasPrefix("-importFrom=") }.flatMap { ImportSource(rawValue: String($0.dropFirst(12))) }
    }

    static var starterShows: [MediaItem] {
        continueItems.compactMap { track in
            Int(track.tvId).map {
                MediaItem(id: $0, title: nil, name: track.tvTitle, overview: nil, poster_path: track.posterPath ?? "/none.jpg", backdrop_path: nil,
                          release_date: nil, first_air_date: nil, vote_average: nil, media_type: "tv", genre_ids: nil)
            }
        }
    }

    static var libraryEntries: [LibraryEntry] {
        continueItems.map {
            LibraryEntry(kind: .tv, id: $0.tvId, title: $0.tvTitle ?? "", posterPath: $0.posterPath, year: 2016, rating: 9, lists: [.watching],
                         activityAt: nil, watched: $0.watchedEpisodeCount, aired: $0.airedEpisodeCount)
        } + [("27205", "Inception", "/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg"), ("157336", "Interstellar", "/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg")].map {
            LibraryEntry(kind: .movie, id: $0.0, title: $0.1, posterPath: $0.2, year: 2014, rating: 10, lists: [.watched, .favourites],
                         activityAt: nil, watched: 1, aired: nil)
        }
    }

    static func weekAhead(from today: Date) -> [AgendaEpisode] {
        [(0, 95480, "Slow Horses", 6, 4, nil), (1, 110492, "Peacemaker", 2, 8, nil), (1, 90228, "Dune: Prophecy", 2, 3, nil),
         (3, 136315, "The Bear", 5, 1, 8), (5, 94997, "House of the Dragon", 3, 1, nil)].compactMap { days, id, title, season, episode, count in
            guard let date = Calendar.house.date(byAdding: .day, value: days, to: today) else { return nil }
            return AgendaEpisode(tvId: id, title: title, posterPath: nil, season: season, episode: episode, episodeName: nil,
                                 airDate: HomeFeedLogic.key(date, .house), kind: "airing", dayCount: count)
        }
    }

    static var diaryItems: [DiaryActivityItem] {
        let cal = Calendar.house
        let today = cal.startOfDay(for: Date())
        func day(_ offset: Int) -> String {
            let d = cal.date(byAdding: .day, value: offset, to: today) ?? today
            let c = cal.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d-%02d-%02dT12:00:00.000Z", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        return [
            DiaryActivityItem(id: "1b", kind: "episode", mediaId: "1396", title: "Breaking Bad", posterPath: "/ggFHVNu6YYI5L9pCfOacjizRGt.jpg", watchedAt: day(0), rating: 9, note: "The tank scene. I had to pause it.", seasonNumber: 2, episodeNumber: 4, episodeName: "Down"),
            DiaryActivityItem(id: "1", kind: "episode", mediaId: "1396", title: "Breaking Bad", posterPath: "/ggFHVNu6YYI5L9pCfOacjizRGt.jpg", watchedAt: day(0), rating: 8, seasonNumber: 2, episodeNumber: 3, episodeName: "Bit by a Dead Bee"),
            DiaryActivityItem(id: "2", kind: "film", mediaId: "27205", title: "Inception", posterPath: "/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg", subtitle: "Rewatch", isRewatch: true, watchedAt: day(0), rating: 9),
            DiaryActivityItem(id: "3", kind: "episode", mediaId: "66732", title: "Stranger Things", posterPath: "/49WJfeN0moxb9IPfGn8AIqMGskD.jpg", subtitle: "S4E1, The Hellfire Club", watchedAt: day(-1), rating: nil),
            DiaryActivityItem(id: "4", kind: "episode", mediaId: "66732", title: "Stranger Things", posterPath: "/49WJfeN0moxb9IPfGn8AIqMGskD.jpg", subtitle: "S4E2, Vecna's Curse", watchedAt: day(-1), rating: 7),
            DiaryActivityItem(id: "5", kind: "film", mediaId: "157336", title: "Interstellar", posterPath: "/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg", subtitle: nil, watchedAt: day(-3), rating: 10),
            DiaryActivityItem(id: "6", kind: "episode", mediaId: "94997", title: "House of the Dragon", posterPath: "/z2yahl2uefxDCl0nogcRBstwruJ.jpg", subtitle: "S1E5, We Light the Way", watchedAt: day(-5), rating: nil),
            DiaryActivityItem(id: "7", kind: "episode", mediaId: "1396", title: "Breaking Bad", posterPath: "/ggFHVNu6YYI5L9pCfOacjizRGt.jpg", subtitle: "S2E2, Grilled", watchedAt: day(-8), rating: 8),
            DiaryActivityItem(id: "8", kind: "film", mediaId: "27205", title: "Inception", posterPath: "/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg", subtitle: nil, watchedAt: day(-12), rating: 9),
        ]
    }
}
