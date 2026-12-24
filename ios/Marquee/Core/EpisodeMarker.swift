import Foundation

/// Marks the next episode of a tracked show. Used by Home.
///
/// The server owns "what comes next": it reads TMDB's catalog after every mark and returns the
/// updated tracking. This client never guesses across seasons; it only names a later episode
/// in the same season when TMDB's season list confirms it.
enum EpisodeMarker {
    struct Result: Sendable {
        let body: MarkEpisodeBody
        let updated: TrackingRecord?
        /// False when it was already in the diary, logged somewhere else.
        var added = true
    }

    enum MarkError: LocalizedError {
        case noNextEpisode
        var errorDescription: String? { "No next episode to log." }
    }

    /// The next listed episode in the same season, or nil when unknown or the season is over.
    static func laterInSeason(after current: EpisodePointer, seasonEpisodes: [TVEpisode]?) -> EpisodePointer? {
        guard let later = seasonEpisodes?
            .filter({ $0.episode_number > current.episode })
            .min(by: { $0.episode_number < $1.episode_number })
        else { return nil }
        return EpisodePointer(season: current.season, episode: later.episode_number, name: later.name)
    }

    /// Saves at once. The server checks the episode is real and works out what's next.
    static func markNext(track: TrackingRecord) async throws -> Result {
        let body = try await nextBody(track)
        let answer = try await DiaryService.markEpisode(body)
        return Result(body: body, updated: answer.tracking, added: answer.added)
    }

    static func nextBody(_ track: TrackingRecord) async throws -> MarkEpisodeBody {
        guard let tvId = Int(track.tvId), let next = ShowProgress.from(track: track).next else { throw MarkError.noNextEpisode }
        return body(track: track, next: next, season: await savedSeason(tvId: tvId, season: next.season))
    }

    /// `season` is what we already know of that season, if anything.
    static func body(track: TrackingRecord, next: EpisodePointer, season: [TVEpisode]?) -> MarkEpisodeBody {
        let current = season?.first { $0.episode_number == next.episode }
        let later = laterInSeason(after: next, seasonEpisodes: season)
        return MarkEpisodeBody(
            tvId: track.tvId,
            seasonNumber: next.season,
            episodeNumber: next.episode,
            runtimeMinutes: current?.runtime,
            episodeName: current?.name ?? next.name,
            tvTitle: track.tvTitle,
            tvPosterImage: track.posterPath,
            nextSeason: later?.season,
            nextEpisode: later?.episode,
            nextEpisodeName: later?.name
        )
    }

    static func undo(_ body: MarkEpisodeBody) async throws {
        try await DiaryService.unmarkEpisode(body)
    }

    // MARK: Season cache

    private actor SeasonStore {
        private var episodes: [String: (list: [TVEpisode], at: Date)] = [:]
        func get(_ key: String) -> [TVEpisode]? { episodes[key]?.list }
        /// iOS can keep the app alive for days, and new episodes get their names and dates in that time.
        func today(_ key: String) -> [TVEpisode]? { episodes[key].flatMap { $0.at.timeIntervalSinceNow > -60 * 60 * 24 ? $0.list : nil } }
        func set(_ key: String, _ value: [TVEpisode]) { episodes[key] = (value, .now) }
    }

    private static let store = SeasonStore()

    private static func key(_ tvId: Int, _ season: Int) -> String { "\(tvId)-\(season)" }

    /// What this phone already knows of a season, without asking anyone.
    private static func savedSeason(tvId: Int, season: Int) async -> [TVEpisode]? {
        if let hit = await store.get(key(tvId, season)) { return hit }
        return ResponseCache.load([TVEpisode].self, key: "season.\(key(tvId, season))")
    }

    /// That season's episodes, from memory when we've already fetched them. Nil if TMDB has no such season.
    static func seasonEpisodes(tvId: Int, season: Int) async -> [TVEpisode]? {
        if let hit = await store.today(key(tvId, season)) { return hit }
        let file = "season.\(key(tvId, season))"
        if let today = ResponseCache.load([TVEpisode].self, key: file, maxAge: 60 * 60 * 24) {
            await store.set(key(tvId, season), today)
            return today
        }
        // No signal: last week's list is better than none.
        guard let episodes = try? await TMDBService.season(tvId: tvId, season: season).episodes else {
            return ResponseCache.load([TVEpisode].self, key: file)
        }
        await store.set(key(tvId, season), episodes)
        ResponseCache.store(episodes, key: file)
        return episodes
    }

    /// Warms the season cache for each show's next episode so a tap can advance instantly.
    static func prefetch(_ tracks: [TrackingRecord]) async {
        await withTaskGroup(of: Void.self) { group in
            for track in tracks {
                guard let tvId = Int(track.tvId), let next = ShowProgress.from(track: track).next else { continue }
                group.addTask { _ = await seasonEpisodes(tvId: tvId, season: next.season) }
            }
        }
    }

    /// The row right after marking, for an instant update. Only when the cached season list confirms
    /// a later episode; otherwise nil and the row waits for the server's answer.
    static func preview(_ item: UpNextItem) async -> UpNextItem? {
        let track = item.track
        guard let tvId = Int(track.tvId), let next = ShowProgress.from(track: track).next,
              let cached = await store.get(key(tvId, next.season)),
              cached.contains(where: { $0.episode_number == next.episode }),
              let later = laterInSeason(after: next, seasonEpisodes: cached)
        else { return nil }
        let episode = cached.first { $0.episode_number == later.episode }
        return UpNextItem(track: advanced(track, watched: next, next: later), nextAirDate: episode?.air_date, nextRuntime: episode?.runtime)
    }

    static func advanced(_ t: TrackingRecord, watched: EpisodePointer, next: EpisodePointer?) -> TrackingRecord {
        TrackingRecord(
            tvId: t.tvId, status: t.status, tvTitle: t.tvTitle, tvPosterImage: t.tvPosterImage, tvPost: t.tvPost,
            rating: t.rating, nextSeason: next?.season, nextEpisode: next?.episode,
            nextEpisodeName: next?.name, lastSeason: watched.season, lastEpisode: watched.episode,
            watchedEpisodeCount: (t.watchedEpisodeCount ?? 0) + 1, totalEpisodes: t.totalEpisodes,
            airedEpisodeCount: t.airedEpisodeCount, timesCompleted: t.timesCompleted,
            activeRewatchSessionId: t.activeRewatchSessionId
        )
    }
}
