import Foundation

enum DiaryService {
    // MARK: Movies

    /// Downloads the diary export and saves it to a temporary file ready to share (URL and size).
    static func exportDiary(_ format: DiaryExportFormat) async throws -> (url: URL, bytes: Int) {
        let data = try await APIClient.shared.getData(
            "/api/diary/export",
            query: [URLQueryItem(name: "format", value: format.query)]
        )
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(format.fileName())
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return (url, data.count)
    }

    /// "Your notes": every note, newest first; `query` filters by note or title.
    static func notes(query: String = "") async throws -> [DiaryNoteEntry] {
        var items: [URLQueryItem] = []
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { items.append(URLQueryItem(name: "q", value: q)) }
        let res: DiaryNotesResponse = try await APIClient.shared.get("/api/diary/notes", query: items)
        return res.notes ?? []
    }

    /// Shows a change in the library now, and takes it back if the save fails.
    private static func saving<T: Sendable>(_ change: LibraryChange, _ request: () async throws -> T) async throws -> T {
        let undo = await LibraryStore.shared.apply(change)
        do {
            return try await request()
        } catch {
            await LibraryStore.shared.restore(undo)
            throw error
        }
    }

    /// Sends a change, or keeps it on the phone until there's a signal. Nil when it's waiting.
    private static func write<T: Decodable & Sendable>(_ item: OutboxItem) async throws -> T? {
        guard let data = try await Outbox.shared.send(item) else { return nil }
        // It's saved, whatever the answer looks like. Failing here would ask you to log it twice.
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Every title in the diary. Revalidated with ETag, like the index.
    static func libraryAll() async throws -> [LibraryEntry] {
        let res: LibraryResponse = try await APIClient.shared.get("/api/library")
        return res.items
    }

    /// One request for the show page; older servers (404) get the five separate calls.
    static func tvState(id: String) async throws -> TVUserState {
        do {
            return try await APIClient.shared.get("/api/me/tv/\(id)")
        } catch where HomeService.shouldFallback(error) {
            async let fav = tvFavorited(id: id)
            async let list = tvWatchlisted(id: id)
            async let track = tracking(for: id)
            async let eps = watchedEpisodes(tvId: id)
            async let rewatch = rewatchState(tvId: id)
            return TVUserState(
                favorited: try? await fav, watchlisted: try? await list, tracking: try? await track,
                episodes: try? await eps, rewatch: try? await rewatch
            )
        }
    }

    /// One request for the film page; older servers (404) get the three separate calls.
    static func movieState(id: String) async throws -> MovieUserState {
        do {
            return try await APIClient.shared.get("/api/me/movie/\(id)")
        } catch where HomeService.shouldFallback(error) {
            async let fav = movieFavorited(id: id)
            async let list = movieWatchlisted(id: id)
            async let watched = movieWatched(id: id)
            return MovieUserState(favorited: try? await fav, watchlisted: try? await list, watched: try? await watched)
        }
    }

    static func movieFavorited(id: String) async throws -> Bool {
        let res: FavoritedResponse = try await APIClient.shared.post(
            "/api/favorite/favorited",
            body: ["movieId": id]
        )
        return res.favorited ?? false
    }

    static func addMovieFavorite(_ body: MovieIdBody) async throws {
        let _: SuccessMessage? = try await saving(.add(body.entry, to: .favourites)) {
            try await write(OutboxItem(path: "/api/favorite/addToFavorite", body: body, subject: "favourites:movie:\(body.movieId)", title: body.movieTitle, kind: .toggle(true)))
        }
    }

    static func removeMovieFavorite(id: String) async throws {
        let _: SuccessMessage? = try await saving(.remove(id: id, kind: .movie, from: .favourites)) {
            try await write(OutboxItem(path: "/api/favorite/removeFromFavorite", body: ["movieId": id], subject: "favourites:movie:\(id)", title: "that change", kind: .toggle(false)))
        }
    }

    static func movieWatched(id: String) async throws -> WatchedResponse {
        try await APIClient.shared.post("/api/watch/watched", body: ["movieId": id])
    }

    @discardableResult
    /// Logs a watch: now by default, or on `watchedAt`, with an optional note.
    static func addMovieWatched(
        _ body: MovieIdBody,
        rating: Double? = nil,
        watchedAt: Date? = nil,
        note: String? = nil,
        clientId: String = UUID().uuidString.lowercased()
    ) async throws -> FilmWatchMutationResponse {
        struct Body: Encodable {
            let movieId: String
            let movieTitle: String?
            let moviePosterImage: String?
            let movieRuntime: String?
            let rating: Double?
            let watchedAt: String?
            let note: String?
            /// Sent twice, saved once.
            let clientId: String
        }
        let at = ISODate.string(watchedAt ?? .now)
        let sent = Body(movieId: body.movieId, movieTitle: body.movieTitle, moviePosterImage: body.moviePosterImage, movieRuntime: body.movieRuntime,
                        rating: rating, watchedAt: watchedAt.map(ISODate.string), note: note, clientId: clientId)
        let item = OutboxItem(path: "/api/watch/addToWatch", body: sent, subject: "watch:\(clientId)", title: body.movieTitle, kind: .log(true), dated: true)
        let res: FilmWatchMutationResponse? = try await saving(.add(body.entry, to: .watched)) { try await write(item) }
        return res ?? FilmWatchMutationResponse(success: true, watchedAt: at, rating: rating.map { $0 * 2 }, watchCount: nil, isRewatch: nil, playId: waitingPlay + clientId, watched: true, mode: nil, deletedCount: nil)
    }

    /// Starts the id of a watch that's still on the phone. The rest is its client id.
    static let waitingPlay = "waiting:"

    /// Changes the date and/or note of one film log; returns the film's updated summary, or nil
    /// when the log is still on the phone and the change waits behind it.
    /// `rating`: stars for this watch (0 clears); nil leaves it.
    static func updateFilmPlay(playId: String, watchedAt: Date?, note: String?, rating: Double? = nil) async throws -> WatchedResponse? {
        struct Body: Encodable {
            var playId: String?
            var clientId: String?
            let watchedAt: String?
            let note: String?
            let rating: Double?
        }
        var body = Body(watchedAt: watchedAt.map(ISODate.string), note: note, rating: rating)
        guard playId.hasPrefix(waitingPlay) else {
            body.playId = playId
            let res: WatchedResponse = try await APIClient.shared.post("/api/watch/play/update", body: body)
            return res
        }
        let clientId = String(playId.dropFirst(waitingPlay.count))
        body.clientId = clientId
        return try await write(OutboxItem(path: "/api/watch/play/update", body: body, subject: "watch:\(clientId)", title: "that change", kind: .set))
    }

    /// Takes back one log this phone made. Safe to send twice, and never touches another watch.
    static func removeMovieWatched(id: String, clientId: String) async throws {
        let item = OutboxItem(path: "/api/watch/removeFromWatched", body: ["movieId": id, "clientId": clientId], subject: "watch:\(clientId)", title: "that change", kind: .log(false))
        let _: FilmWatchMutationResponse? = try await saving(.remove(id: id, kind: .movie, from: .watched)) { try await write(item) }
    }

    static func movieWatchlisted(id: String) async throws -> Bool {
        let res: WatchlistedResponse = try await APIClient.shared.post(
            "/api/watchlist/watchlisted",
            body: ["movieId": id]
        )
        return res.watchlisted ?? false
    }

    static func addMovieWatchlist(_ body: MovieIdBody) async throws {
        let _: SuccessMessage? = try await saving(.add(body.entry, to: .watchlist)) {
            try await write(OutboxItem(path: "/api/watchlist/addToWatchlist", body: body, subject: "watchlist:movie:\(body.movieId)", title: body.movieTitle, kind: .toggle(true)))
        }
    }

    static func removeMovieWatchlist(id: String) async throws {
        let _: SuccessMessage? = try await saving(.remove(id: id, kind: .movie, from: .watchlist)) {
            try await write(OutboxItem(path: "/api/watchlist/removeFromWatchlist", body: ["movieId": id], subject: "watchlist:movie:\(id)", title: "that change", kind: .toggle(false)))
        }
    }

    static func movieWatchlist() async throws -> [FavoriteMovieDoc] {
        let res: MovieWatchlistResponse = try await APIClient.shared.post("/api/watchlist/getMovieWatchlist", body: [String: String]())
        return res.watchlist ?? []
    }

    // MARK: TV lists

    static func tvFavorited(id: String) async throws -> Bool {
        let res: FavoritedResponse = try await APIClient.shared.post(
            "/api/tv/favorite/favorited",
            body: ["tvId": id]
        )
        return res.favorited ?? false
    }

    static func addTVFavorite(_ body: TVIdBody) async throws {
        let _: SuccessMessage? = try await saving(.add(body.entry, to: .favourites)) {
            try await write(OutboxItem(path: "/api/tv/favorite/addToFavorite", body: body, subject: "favourites:tv:\(body.tvId)", title: body.tvTitle, kind: .toggle(true)))
        }
    }

    static func removeTVFavorite(id: String) async throws {
        let _: SuccessMessage? = try await saving(.remove(id: id, kind: .tv, from: .favourites)) {
            try await write(OutboxItem(path: "/api/tv/favorite/removeFromFavorite", body: ["tvId": id], subject: "favourites:tv:\(id)", title: "that change", kind: .toggle(false)))
        }
    }

    static func tvWatchlisted(id: String) async throws -> Bool {
        let res: WatchlistedResponse = try await APIClient.shared.post(
            "/api/tv/watchlist/watchlisted",
            body: ["tvId": id]
        )
        return res.watchlisted ?? false
    }

    static func addTVWatchlist(_ body: TVIdBody) async throws {
        let _: SuccessMessage? = try await saving(.add(body.entry, to: .watchlist)) {
            try await write(OutboxItem(path: "/api/tv/watchlist/addToWatchlist", body: body, subject: "watchlist:tv:\(body.tvId)", title: body.tvTitle, kind: .toggle(true)))
        }
    }

    static func removeTVWatchlist(id: String) async throws {
        let _: SuccessMessage? = try await saving(.remove(id: id, kind: .tv, from: .watchlist)) {
            try await write(OutboxItem(path: "/api/tv/watchlist/removeFromWatchlist", body: ["tvId": id], subject: "watchlist:tv:\(id)", title: "that change", kind: .toggle(false)))
        }
    }

    static func tvWatchlist() async throws -> [FavoriteTVDoc] {
        let res: TVWatchlistResponse = try await APIClient.shared.post("/api/tv/watchlist/getTvWatchlist", body: [String: String]())
        return res.watchlist ?? []
    }

    // MARK: Episodes / tracking

    static func watchedEpisodes(tvId: String) async throws -> [WatchedEpisodeDoc] {
        let res: WatchedEpisodesResponse = try await APIClient.shared.get("/api/tv/episodes/\(tvId)")
        return res.episodes ?? []
    }

    /// Returns the show's updated tracking, so callers don't need a second request.
    @discardableResult
    static func markEpisode(_ body: MarkEpisodeBody) async throws -> (tracking: TrackingRecord?, added: Bool) {
        let res: TrackingShowResponse? = try await write(OutboxItem(path: "/api/tv/episodes/mark", body: body, subject: body.subject, title: body.tvTitle, kind: .log(true), dated: true))
        await LibraryStore.shared.absorb(res?.tracking)
        return (res?.tracking, res?.added ?? true)
    }

    /// Changes the date and/or note of an episode you logged.
    /// `rating`: stars (0 clears); nil leaves it.
    static func updateEpisodeLog(tvId: String, season: Int, episode: Int, watchedAt: Date?, note: String?, rating: Double? = nil) async throws -> WatchedEpisodeDoc? {
        struct Body: Encodable {
            let tvId: String
            let seasonNumber: Int
            let episodeNumber: Int
            let watchedAt: String?
            let note: String?
            let rating: Double?
        }
        let res: EpisodeLogUpdateResponse = try await APIClient.shared.post(
            "/api/tv/episodes/update",
            body: Body(tvId: tvId, seasonNumber: season, episodeNumber: episode, watchedAt: watchedAt.map(ISODate.string), note: note, rating: rating)
        )
        return res.episode
    }

    static func unmarkEpisode(_ body: MarkEpisodeBody) async throws {
        let _: SuccessMessage? = try await write(OutboxItem(path: "/api/tv/episodes/unmark", body: body, subject: body.subject, title: body.tvTitle, kind: .log(false)))
    }

    static func markBatch(_ body: BatchEpisodesBody) async throws -> EpisodeBatchResponse {
        let item = OutboxItem(path: "/api/tv/episodes/mark-batch", body: body, subject: body.subject, title: body.tvTitle, kind: .log(true), dated: true)
        let res: EpisodeBatchResponse? = try await write(item)
        await LibraryStore.shared.absorb(res?.tracking)
        return res ?? EpisodeBatchResponse(success: true, tracking: nil, episodes: nil)
    }

    static func unmarkBatch(_ body: BatchEpisodesBody) async throws -> EpisodeBatchResponse {
        let item = OutboxItem(path: "/api/tv/episodes/unmark-batch", body: body, subject: body.subject, title: body.tvTitle, kind: .log(false))
        let res: EpisodeBatchResponse? = try await write(item)
        await LibraryStore.shared.absorb(res?.tracking)
        return res ?? EpisodeBatchResponse(success: true, tracking: nil, episodes: nil)
    }

    @discardableResult
    static func startTracking(_ body: TrackingStartBody) async throws -> TrackingRecord? {
        let res: TrackingStartResponse = try await APIClient.shared.post("/api/tv/tracking/start", body: body)
        await LibraryStore.shared.absorb(res.tracking)
        return res.tracking
    }

    /// Returns the updated tracking the server sends back.
    @discardableResult
    static func stopTracking(tvId: String, status: String = "paused") async throws -> TrackingRecord? {
        let res: TrackingShowResponse = try await APIClient.shared.post(
            "/api/tv/tracking/stop",
            body: TrackingStopBody(tvId: tvId, status: status)
        )
        await LibraryStore.shared.absorb(res.tracking)
        return res.tracking
    }

    /// Returns the updated tracking the server sends back.
    @discardableResult
    static func resumeTracking(tvId: String) async throws -> TrackingRecord? {
        let res: TrackingShowResponse = try await APIClient.shared.post("/api/tv/tracking/resume", body: ["tvId": tvId])
        return res.tracking
    }

    static func tracking(for tvId: String) async throws -> TrackingRecord? {
        let res: TrackingShowResponse = try await APIClient.shared.get("/api/tv/tracking/show/\(tvId)")
        return res.tracking
    }

    static func activity(limit: Int) async throws -> [DiaryActivityItem] {
        let res: DiaryActivityResponse = try await APIClient.shared.get(
            "/api/diary/activity",
            query: [URLQueryItem(name: "limit", value: String(limit))]
        )
        return res.items ?? []
    }

    /// Everything logged in one month, "2026-12", newest first.
    static func activity(month: String) async throws -> [DiaryActivityItem] {
        let res: DiaryActivityResponse = try await APIClient.shared.get(
            "/api/diary/activity",
            query: [URLQueryItem(name: "month", value: month)]
        )
        return res.items ?? []
    }

    /// Removes this log and no other watch of the same title.
    static func removeLog(_ item: DiaryActivityItem) async throws {
        try await removeLog(kind: item.kind, id: item.id, mediaId: item.isFilm ? item.mediaId : nil)
    }

    /// `mediaId`: the film's, so the library can change with it.
    static func removeLog(kind: String, id: String, mediaId film: String?) async throws {
        struct Response: Decodable, Sendable { let tracking: TrackingRecord? }
        let send = { () async throws -> Response in
            try await APIClient.shared.post("/api/diary/remove", body: ["kind": kind, "id": id])
        }
        if let film {
            _ = try await saving(.remove(id: film, kind: .movie, from: .watched), send)
        } else {
            await LibraryStore.shared.absorb(try await send().tracking)
        }
        HomeService.clearCache()
    }

    static func continueWatching() async throws -> [TrackingRecord] {
        let res: ContinueResponse = try await APIClient.shared.get("/api/tv/tracking/continue")
        return res.tracks ?? []
    }

    static func library(tab: String) async throws -> [TrackingRecord] {
        let res: LibraryTabResponse = try await APIClient.shared.get("/api/tv/tracking/library/\(tab)")
        return res.tracks ?? []
    }

    /// 0 clears it.
    static func rateShow(tvId: String, rating: Double) async throws {
        let body = RateTVBody(tvId: tvId, rating: rating > 0 ? rating : nil)
        let _: SuccessMessage? = try await saving(.rate(id: tvId, kind: .tv, rating: rating)) {
            try await write(OutboxItem(path: "/api/tv/tracking/rate", body: body, subject: "rate:tv:\(tvId)", title: "that rating", kind: .set))
        }
    }

    // MARK: Rewatch sessions

    static func rewatchState(tvId: String) async throws -> RewatchStateResponse {
        try await APIClient.shared.get("/api/tv/rewatch/\(tvId)")
    }

    @discardableResult
    static func startRewatch(_ body: TrackingStartBody, totalEpisodes: Int? = nil, airedEpisodeCount: Int? = nil) async throws -> RewatchMutationResponse {
        struct Body: Encodable {
            let tvId: String
            let tvTitle: String?
            let tvPosterImage: String?
            let totalEpisodes: Int?
            let airedEpisodeCount: Int?
            let nextSeason: Int?
            let nextEpisode: Int?
        }
        return try await APIClient.shared.post(
            "/api/tv/rewatch/start",
            body: Body(
                tvId: body.tvId,
                tvTitle: body.tvTitle,
                tvPosterImage: body.tvPosterImage,
                totalEpisodes: totalEpisodes,
                airedEpisodeCount: airedEpisodeCount,
                nextSeason: 1,
                nextEpisode: 1
            )
        )
    }

    @discardableResult
    static func cancelRewatch(tvId: String) async throws -> RewatchMutationResponse {
        try await APIClient.shared.post("/api/tv/rewatch/cancel", body: ["tvId": tvId])
    }

    @discardableResult
    static func markRewatchBatch(_ body: BatchEpisodesBody) async throws -> RewatchMutationResponse {
        try await APIClient.shared.post("/api/tv/rewatch/mark-batch", body: body)
    }

    @discardableResult
    static func unmarkRewatchBatch(_ body: BatchEpisodesBody) async throws -> RewatchMutationResponse {
        try await APIClient.shared.post("/api/tv/rewatch/unmark-batch", body: body)
    }

    /// Casual rewatch play — does not enter structured rewatching.
    static func logRewatchEpisode(_ body: MarkEpisodeBody) async throws -> RewatchMutationResponse {
        try await APIClient.shared.post("/api/tv/rewatch/log", body: body)
    }

    static func undoEpisodePlayBatch(_ body: BatchEpisodesBody) async throws -> RewatchMutationResponse {
        try await APIClient.shared.post("/api/tv/rewatch/undo-play-batch", body: body)
    }

    // MARK: Stats / import

    static func weekRecap() async throws -> WeekRecap {
        let env: WeekRecapEnvelope = try await APIClient.shared.get("/api/stats/week-recap")
        return env.recap ?? WeekRecap(
            episodesThisWeek: 0,
            filmsThisWeek: 0,
            tvMinsThisWeek: 0,
            filmMinsThisWeek: 0,
            totalMinsThisWeek: 0,
            streak: 0,
            insight: nil
        )
    }

    private static let dashboardCacheKey = "stats.dashboard.v1"

    /// Last stats seen on this device — shown instantly while a fresh copy loads.
    static func cachedDashboardStats() -> DashboardStats? {
        ResponseCache.load(DashboardStats.self, key: dashboardCacheKey)
    }

    static func dashboardStats(refresh: Bool = false) async throws -> DashboardStats {
        var query: [URLQueryItem] = []
        if refresh { query.append(URLQueryItem(name: "refresh", value: "1")) }
        var env: DashboardStatsEnvelope = try await APIClient.shared.get("/api/stats/dashboard", query: query)
        // Stale answer: the server is rebuilding in the background; ask once more shortly.
        // Callers already show the device's copy, so this wait isn't visible.
        if env.stale == true {
            try? await Task.sleep(for: .milliseconds(1500))
            if let fresh: DashboardStatsEnvelope = try? await APIClient.shared.get("/api/stats/dashboard") {
                env = fresh
            }
        }
        if let stats = env.stats { ResponseCache.store(stats, key: dashboardCacheKey) }
        return env.stats ?? DashboardStats(
            insight: nil, overview: nil, library: nil, taste: nil, year: nil,
            week: nil, activity: nil, funFacts: nil, films: nil, ratings: nil, milestones: nil,
            rhythm: nil, lobbyType: nil, seasonArcs: nil, biggestNight: nil, hotTakes: nil,
            previousYear: nil, memberSince: nil
        )
    }

    static func importStatus() async throws -> ImportStatusResponse {
        try await APIClient.shared.get("/api/import/tvtime/status")
    }

    static func uploadTVTime(fileURL: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> ImportStatusResponse {
        try await APIClient.shared.upload("/api/import/tvtime", fileURL: fileURL, progress: progress)
    }
}

private extension MovieIdBody {
    var entry: LibraryEntry {
        LibraryEntry(kind: .movie, id: movieId, title: movieTitle ?? "", posterPath: moviePosterImage, year: nil, rating: nil, lists: [],
                     activityAt: nil, watched: nil, aired: nil)
    }
}

private extension TVIdBody {
    var entry: LibraryEntry {
        LibraryEntry(kind: .tv, id: tvId, title: tvTitle ?? "", posterPath: tvPosterImage, year: nil, rating: nil, lists: [],
                     activityAt: nil, watched: nil, aired: nil)
    }
}
