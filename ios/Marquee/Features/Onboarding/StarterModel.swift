import Foundation

/// The calls day one makes, so tests can stand in for them.
struct StarterServer: Sendable {
    var detail: @Sendable (Int) async throws -> TVDetail
    var season: @Sendable (Int, Int) async -> [TVEpisode]?
    var start: @Sendable (TrackingStartBody) async throws -> Void
    var mark: @Sendable (BatchEpisodesBody) async throws -> Void

    static let live = StarterServer(
        detail: { try await TMDBService.tvDetail(id: $0) },
        season: { await EpisodeMarker.seasonEpisodes(tvId: $0, season: $1) },
        start: { _ = try await DiaryService.startTracking($0) },
        mark: { _ = try await DiaryService.markBatch($0) }
    )
}

/// Day one: what you're in the middle of, and how far in. Saved as you go, so closing the app loses nothing.
@MainActor
@Observable
final class StarterModel {
    enum Step: Codable, Equatable { case picks, position(Int) }

    private struct Saved: Codable {
        var done = false
        var step = Step.picks
        var picks: [MediaItem] = []
        var positions: [Int: EpisodePointer] = [:]
    }

    static let shared = StarterModel()
    private static let key = "starter"

    private(set) var isOpen = false
    private(set) var step = Step.picks
    private(set) var picks: [MediaItem] = []
    /// The last episode you've seen. No entry means just starting.
    var positions: [Int: EpisodePointer] = [:] { didSet { save() } }
    private(set) var details: [Int: TVDetail] = [:]
    private(set) var missing: Set<Int> = []
    /// Picks that didn't save.
    private(set) var failed: [Int] = []
    /// Home waits for this before asking the server what's there.
    private(set) var saving: Task<[Int], Never>?

    @ObservationIgnored private let server: StarterServer
    @ObservationIgnored private var done = false
    @ObservationIgnored private var restoring = false

    init(server: StarterServer = .live) { self.server = server }

    // MARK: - Opening

    /// Picks up where you left off, if you left off.
    @discardableResult
    func resume() -> Bool {
        guard let saved = ResponseCache.load(Saved.self, key: Self.key, maxAge: .infinity) else { return false }
        done = saved.done
        guard !saved.picks.isEmpty else { return false }
        // The diary was filled somewhere else since.
        if !done, let home = HomeService.cached(), !HomeFeedLogic.isStarter(home) { return false }
        restoring = true
        (picks, positions, step) = (saved.picks, saved.positions, saved.step)
        restoring = false
        // The app closed before these were saved.
        if done { retry(); return false }
        isOpen = true
        return true
    }

    /// Only an empty diary is asked, and only once.
    func offer(for feed: HomeFeed) {
        guard HomeFeedLogic.isStarter(feed) else {
            // Half-made picks on file would open again on a launch without Home's saved copy.
            let saved = ResponseCache.load(Saved.self, key: Self.key, maxAge: .infinity)
            if isOpen || (saved.map { !$0.done && !$0.picks.isEmpty } ?? false) { skip() }
            return
        }
        guard !isOpen, saving == nil else { return }
        if ResponseCache.load(Saved.self, key: Self.key, maxAge: .infinity)?.done == true { done = true }
        if !done { isOpen = true }
    }

    /// From the empty Home, whenever you like.
    func open() {
        step = .picks
        isOpen = true
    }

    func skip() {
        close()
        picks = []
        positions = [:]
        save()
    }

    /// The next account starts from nothing.
    func reset() {
        saving?.cancel()
        restoring = true
        (isOpen, step, picks, positions, details, missing, failed, saving, done) = (false, .picks, [], [:], [:], [], [], nil, false)
        restoring = false
    }

    private func close() {
        done = true
        isOpen = false
        step = .picks
    }

    private func save() {
        guard !restoring else { return }
        ResponseCache.store(Saved(done: done, step: step, picks: picks, positions: positions), key: Self.key)
    }

    // MARK: - Picking

    func toggle(_ show: MediaItem) {
        if let index = picks.firstIndex(where: { $0.id == show.id }) {
            picks.remove(at: index)
            positions[show.id] = nil
        } else {
            picks.append(show)
            Task { await load(show.id) }
        }
        save()
    }

    func next() {
        switch step {
        case .picks: step = .position(0)
        case .position(let n): step = .position(min(n + 1, picks.count - 1))
        }
        save()
    }

    func back() {
        if case .position(let n) = step { step = n == 0 ? .picks : .position(n - 1) }
        save()
    }

    // MARK: - How far in

    func load(_ id: Int) async {
        guard details[id] == nil else { return }
        missing.remove(id)
        if let detail = try? await server.detail(id) { details[id] = detail } else if !Task.isCancelled { missing.insert(id) }
    }

    func season(_ number: Int, of id: Int) async -> [TVEpisode]? { await server.season(id, number) }

    /// The real seasons, in order.
    func seasons(of id: Int) -> [SeasonInfo] {
        (details[id]?.seasons ?? []).map { SeasonInfo(number: $0.season_number, episodeCount: $0.episode_count ?? 0) }
            .filter { $0.number > 0 && $0.episodeCount > 0 }
            .sorted { $0.number < $1.number }
    }

    /// "Just starting season 3" is everything before it.
    nonisolated static func start(of season: Int, in seasons: [Int]) -> EpisodePointer? {
        seasons.filter { $0 < season }.max().map { EpisodePointer(season: $0, episode: .max) }
    }

    /// Episodes watched, for the strip.
    func watchedKeys(of id: Int) -> Set<String> {
        guard let last = positions[id] else { return [] }
        return Set(seasons(of: id).filter { $0.number <= last.season }.flatMap { season in
            (1...(season.number < last.season ? season.episodeCount : max(1, min(last.episode, season.episodeCount)))).map { "\(season.number)-\($0)" }
        })
    }

    // MARK: - Saving

    /// Home as it will be, before the server has heard about it.
    func homeFeed() -> HomeFeed {
        var feed = HomeFeed.empty
        feed.upNext = picks.compactMap { show in
            let seasons = seasons(of: show.id), last = positions[show.id]
            var next: EpisodePointer? = EpisodePointer(season: seasons.first?.number ?? 1, episode: 1)
            if let last {
                let here = seasons.first { $0.number == last.season }
                next = last.episode < here?.episodeCount ?? 0
                    ? EpisodePointer(season: last.season, episode: last.episode + 1)
                    : seasons.first { $0.number > last.season }.map { EpisodePointer(season: $0.number, episode: 1) }
            }
            guard let next else { return nil }
            return UpNextItem(track: TrackingRecord(
                tvId: String(show.id), status: "watching", tvTitle: show.displayTitle, tvPosterImage: show.poster_path,
                nextSeason: next.season, nextEpisode: next.episode,
                watchedEpisodeCount: watchedKeys(of: show.id).count,
                totalEpisodes: seasons.reduce(0) { $0 + $1.episodeCount }
            ))
        }
        return feed
    }

    /// Closes at once and saves behind the move to Home.
    func leaveForHome() {
        HomeService.store(homeFeed())
        close()
        save()
        retry()
    }

    func retry() {
        let task = Task { await finish() }
        saving = task
        Task {
            _ = await task.value
            if saving == task { saving = nil }
        }
    }

    /// Saves every pick. Returns the ones that wouldn't save; they stay, to try again.
    func finish() async -> [Int] {
        let work = picks.map { ($0, positions[$0.id]) }
        let lost = await withTaskGroup(of: Int?.self) { [server] group in
            for (show, last) in work {
                group.addTask {
                    do { try await Self.save(show, last, server) } catch { return show.id }
                    return nil
                }
            }
            var lost: Set<Int> = []
            for await id in group { if let id { lost.insert(id) } }
            return lost
        }
        guard !Task.isCancelled else { return [] }
        picks.removeAll { !lost.contains($0.id) }
        failed = picks.map(\.id)
        save()
        return failed
    }

    nonisolated private static func save(_ show: MediaItem, _ last: EpisodePointer?, _ server: StarterServer) async throws {
        let id = String(show.id)
        guard let last else {
            return try await server.start(TrackingStartBody(tvId: id, tvTitle: show.displayTitle, tvPosterImage: show.poster_path))
        }
        let detail = try await server.detail(show.id)
        var episodes: [EpisodeRef] = []
        for season in (detail.seasons ?? []).map(\.season_number).filter({ $0 > 0 && $0 <= last.season }).sorted() {
            guard let all = await server.season(show.id, season) else { throw APIError.empty }
            episodes += all.filter { $0.hasAired && (season < last.season || $0.episode_number <= last.episode) }.map {
                EpisodeRef(seasonNumber: season, episodeNumber: $0.episode_number, runtimeMinutes: $0.runtime, episodeName: $0.name, tmdbEpisodeId: String($0.id))
            }
        }
        guard !episodes.isEmpty else { throw APIError.empty }
        try await server.mark(BatchEpisodesBody(
            tvId: id, episodes: episodes, tvTitle: show.displayTitle, tvPosterImage: show.poster_path,
            tvBackdropImage: detail.backdrop_path, totalEpisodes: detail.number_of_episodes, undated: true
        ))
    }
}
