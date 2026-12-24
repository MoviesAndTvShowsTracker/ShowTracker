import Foundation
import Observation

/// What the server says after a change. Nil means "no news".
struct ShowChange: Sendable {
    var tracking: TrackingRecord?
    var plays: [String: Int]?
    var playDates: [String: [String]]?
    /// The last episode of a rewatch: the server closes it, so there is nothing to untick any more.
    var rewatchDone = false
}

/// The calls that tick and untick episodes, so tests can stand in for them.
struct ShowServer: Sendable {
    var season: @Sendable (_ tvId: Int, _ number: Int) async -> [TVEpisode]?
    var mark: @MainActor (_ body: BatchEpisodesBody, _ rewatching: Bool) async throws -> ShowChange
    var unmark: @MainActor (_ body: BatchEpisodesBody, _ rewatching: Bool) async throws -> ShowChange

    static let live = ShowServer(
        season: { await EpisodeMarker.seasonEpisodes(tvId: $0, season: $1) },
        mark: { body, rewatching in
            if rewatching { return ShowChange(try await DiaryService.markRewatchBatch(body)) }
            return ShowChange(tracking: try await DiaryService.markBatch(body).tracking)
        },
        unmark: { body, rewatching in
            if rewatching { return ShowChange(try await DiaryService.unmarkRewatchBatch(body)) }
            return ShowChange(tracking: try await DiaryService.unmarkBatch(body).tracking)
        }
    )
}

extension ShowChange {
    init(_ res: RewatchMutationResponse) {
        self.init(tracking: res.tracking, plays: res.playCounts, playDates: res.playDates, rewatchDone: res.completed == true)
    }
}

/// One show: what it is, what you've watched, and every change you can make.
/// Ticks land at once; saves go out one at a time, and a failed one is put back.
@MainActor
@Observable
final class ShowModel {
    enum Sheet: Identifiable, Hashable {
        case new(TVEpisode, pickDay: Bool), edit(TVEpisode), rateShow, actions, share
        /// You're both on this one: did you watch it together?
        case who(TVEpisode)

        var id: String {
            switch self {
            case .new(let ep, _): "new-\(ep.diaryKey)"
            case .edit(let ep): "edit-\(ep.diaryKey)"
            case .rateShow: "show"
            case .actions: "actions"
            case .share: "share"
            case .who(let ep): "who-\(ep.diaryKey)"
            }
        }
    }

    private struct Saved: Codable {
        let detail: TVDetail
        let log: ShowLog
    }

    private struct LastLog {
        let episodes: [TVEpisode]
        let before: ShowLog
        let rewatching: Bool
        /// Logged over a saved copy that may be old.
        let offline: Bool
        /// Went in both diaries, under this log's id.
        let both: MarkEpisodeBody?
    }

    let tvId: Int
    var log = ShowLog()
    private(set) var detail: TVDetail?
    var seasons: [SeasonInfo] = []
    private(set) var episodes: [Int: [TVEpisode]] = [:]
    private(set) var missingSeasons: Set<Int> = []
    var season = 1
    private(set) var loading = true
    private(set) var error: String?
    var toast: UndoToast?
    var sheet: Sheet?
    /// The season just finished, for the strip's wave.
    var finished: Int?

    /// Whose diary this is, so a late answer is never saved into someone else's.
    @ObservationIgnored private let owner = APIClient.shared.owner
    @ObservationIgnored private let server: ShowServer
    @ObservationIgnored private let pair: PairStore
    @ObservationIgnored private var refreshing: Task<Bool, Never>?
    /// Working from the saved copy, because nothing answers.
    @ObservationIgnored private var offline = false
    @ObservationIgnored private var line: Task<Void, Never>?
    @ObservationIgnored private var waiting = 0
    @ObservationIgnored private var lastLog: LastLog?
    @ObservationIgnored private var celebrated: Set<Int> = []
    @ObservationIgnored private var choseSeason = false

    init(tvId: Int, server: ShowServer = .live, pair: PairStore = .shared) {
        self.tvId = tvId
        self.server = server
        self.pair = pair
    }

    private var id: String { String(tvId) }
    private var cacheKey: String { "show.\(tvId)" }

    // MARK: - Where you are

    /// Specials never count.
    var watchedCount: Int { log.watched.count { !$0.hasPrefix("0-") } }
    var total: Int { detail?.number_of_episodes ?? seasons.filter { $0.number > 0 }.reduce(0) { $0 + $1.episodeCount } }
    var strip: SeasonStripModel { SeasonStripModel(seasons: seasons, watchedKeys: log.watched) }
    var specials: SeasonInfo? { seasons.first { $0.number == 0 && $0.episodeCount > 0 } }
    var lastSeason: Int { strip.bars.last?.season ?? 1 }

    /// The server's answer, until you've ticked it; then the first one after it that we know of.
    var next: EpisodePointer? {
        if log.tracking?.status == "completed" { return nil }
        let start = TVShowPageLogic.startSeason(seasons.filter { $0.episodeCount > 0 }.map(\.number))
        let told = log.tracking.flatMap { track in
            track.nextSeason.flatMap { s in track.nextEpisode.map { EpisodePointer(season: s, episode: $0) } }
        }
        if told == nil, watchedCount > 0 { return nil }
        // Some shows keep counting from one season to the next, and some skip a season's number.
        func first(of season: Int) -> EpisodePointer { EpisodePointer(season: season, episode: episodes[season]?.first?.episode_number ?? 1) }
        var here = told ?? first(of: start)
        while log.watched.contains("\(here.season)-\(here.episode)") {
            let count = seasons.first { $0.number == here.season }?.episodeCount ?? .max
            let over = episodes[here.season].map { !$0.contains { $0.episode_number > here.episode } } ?? (here.episode >= count)
            if over {
                guard let later = strip.bars.map(\.season).filter({ $0 > here.season }).min() else { return nil }
                here = first(of: later)
            } else {
                here = EpisodePointer(season: here.season, episode: here.episode + 1)
            }
        }
        return here
    }

    func isNext(_ ep: TVEpisode) -> Bool { next.map { $0.season == ep.season_number && $0.episode == ep.episode_number } ?? false }

    /// This show with the person you watch with, if you share it. Your side is what's on this screen.
    var shared: PairShow? {
        guard !log.isRewatching else { return nil }
        return pair.show(id)?.seen(from: PairPlace(next: pairNext, seen: Array(log.watched)))
    }

    /// Finished here, but the server may know of a new season.
    private var pairNext: EpisodePointer? {
        next ?? pair.show(id)?.mine?.next.flatMap { log.watched.contains("\($0.season)-\($0.episode)") ? nil : $0 }
    }

    /// Episodes from one to just before the other, across seasons.
    func gap(from start: EpisodePointer, to end: EpisodePointer?) -> Int? {
        guard let end else { return nil }
        let between = seasons.filter { $0.number >= start.season && $0.number < end.season }.reduce(0) { $0 + $1.episodeCount }
        return between + end.episode - start.episode
    }

    /// The one you're both on.
    func isShared(_ ep: TVEpisode) -> Bool { !log.isRewatching && pairNext?.isSame(as: EpisodePointer(season: ep.season_number ?? 0, episode: ep.episode_number)) == true && pair.isInStep(id, next: pairNext) }

    func watched(in season: Int) -> Int { log.watched.count { $0.hasPrefix("\(season)-") } }

    func isDone(_ season: Int) -> Bool {
        guard let info = seasons.first(where: { $0.number == season }), info.episodeCount > 0 else { return false }
        return watched(in: season) >= info.episodeCount
    }

    /// The season you're looking at, as a picture to share.
    var picture: SharePicture {
        // The show's own numbers when we have them: some seasons don't start at 1.
        let count = seasons.first { $0.number == season }?.episodeCount ?? 0
        let keys = episodes[season]?.map(\.diaryKey) ?? (count > 0 ? (1...count).map { "\(season)-\($0)" } : [])
        return .season(showId: tvId, title: detail?.displayTitle ?? "", number: season, episodes: keys, watched: log.watched, posterPath: detail?.poster_path,
                       with: shared?.theirs.map { (pair.name, Set($0.seen)) })
    }

    func shareFinished() {
        if let finished { choose(finished) }
        toast = nil
        sheet = .share
    }

    // MARK: - Loading

    func load() async {
        if detail == nil, let saved = ResponseCache.load(Saved.self, key: cacheKey) {
            log = saved.log
            show(saved.detail)
        }
        let task = Task { await refresh() }
        refreshing = task
        _ = await task.value
    }

    private func refresh() async -> Bool {
        loading = true
        defer { loading = false }
        do {
            try await Outbox.shared.settle()
            async let detail = TMDBService.tvDetail(id: tvId)
            async let state = DiaryService.tvState(id: id)
            let (fresh, mine) = try await (detail, state)
            // An episode logged while this was on its way is newer than the answer.
            if waiting == 0 { log = ShowLog(state: mine) }
            error = nil
            offline = false
            show(fresh)
            save()
            return true
        } catch {
            guard !Task.isCancelled else { return false }
            self.error = error.localizedDescription
            offline = Outbox.canWait(error)
            return false
        }
    }

    private func show(_ detail: TVDetail) {
        self.detail = detail
        seasons = (detail.seasons ?? []).map { SeasonInfo(number: $0.season_number, episodeCount: $0.episode_count ?? 0) }
        celebrated.formUnion(seasons.map(\.number).filter(isDone))
        if !choseSeason {
            season = next?.season ?? log.tracking?.lastSeason ?? (log.tracking == nil ? strip.bars.first?.season : lastSeason) ?? 1
            if strip.bars.first(where: { $0.season == season }) == nil { season = strip.bars.last?.season ?? season }
        }
    }

    func choose(_ season: Int) {
        choseSeason = true
        self.season = season
    }

    /// This season, then the ones either side, so sliding never waits.
    func loadSeason() async {
        let here = season
        await fetch(here)
        async let before: Void = fetch(here - 1)
        async let after: Void = fetch(here + 1)
        _ = await (before, after)
    }

    private func fetch(_ number: Int) async {
        guard episodes[number] == nil, seasons.contains(where: { $0.number == number && $0.episodeCount > 0 }) else { return }
        let found = await server.season(tvId, number)
        if let found {
            episodes[number] = found
            missingSeasons.remove(number)
        } else if !Task.isCancelled {
            missingSeasons.insert(number)
        }
    }

    /// Every episode in these seasons, or nil if any of them won't load.
    private func catalog(_ numbers: [Int]) async -> [TVEpisode]? {
        await withTaskGroup(of: Void.self) { group in
            for number in numbers { group.addTask { await self.fetch(number) } }
        }
        let found = numbers.compactMap { episodes[$0] }
        return found.count == numbers.count ? found.flatMap { $0 } : nil
    }

    private func save() {
        guard let detail, owner == APIClient.shared.owner else { return }
        ResponseCache.store(Saved(detail: detail, log: log), key: cacheKey)
    }

    // MARK: - Ticking episodes

    /// We only log against what the server says you've watched. Ticking over an old copy would let
    /// Undo delete episodes that were logged somewhere else.
    private func upToDate() async -> Bool {
        guard let refreshing else { return true }
        if await refreshing.value { return true }
        let retry = Task { await refresh() }
        self.refreshing = retry
        if await retry.value { return true }
        // No signal, but the saved copy is here. Marks only ever add, so they can wait for one.
        if offline, detail != nil, !log.isRewatching { return true }
        Haptics.error()
        Feedback.failed("Couldn't reach your diary. Try again.")
        return false
    }

    func tap(_ ep: TVEpisode) async {
        guard await upToDate() else { return }
        var known: [TVEpisode]?
        if ep.hasAired, !log.watched.contains(ep.diaryKey), TVShowPageLogic.isAhead(ep, of: next) {
            known = await catalog(seasons.map(\.number).filter { $0 > 0 && $0 <= (ep.season_number ?? 0) && !isDone($0) })
        }
        switch TVShowPageLogic.tap(ep, next: next, catalog: known, watched: log.watched, rewatching: log.isRewatching) {
        case .log(let episodes):
            if episodes.count == 1, isShared(ep) { sheet = .who(ep) } else { await add(episodes) }
        case .open: sheet = .edit(ep)
        case .takeBack: await takeBack([ep])
        case .notYet: Haptics.tick()
        case .unknown: couldntLoad()
        }
    }

    func logOnly(_ ep: TVEpisode) async {
        guard await upToDate(), ep.hasAired, !log.watched.contains(ep.diaryKey) else { return }
        await add([ep])
    }

    /// One press, both diaries.
    func markTogether(_ ep: TVEpisode) async {
        guard await upToDate(), ep.hasAired, isShared(ep) else { return }
        await add([ep], both: single(ep))
    }

    func mark(season: Int) async {
        guard await upToDate() else { return }
        guard let all = await catalog([season]) else { return couldntLoad() }
        await add(all.filter { $0.hasAired && !log.watched.contains($0.diaryKey) })
    }

    func markShow() async {
        guard await upToDate() else { return }
        guard let all = await catalog(strip.bars.map(\.season).filter { !isDone($0) }) else { return couldntLoad() }
        await add(all.filter { $0.hasAired && !log.watched.contains($0.diaryKey) })
    }

    private func couldntLoad() {
        Haptics.error()
        Feedback.failed("Couldn't load the earlier seasons. Try again.")
    }

    /// `both` is the log that goes in the two diaries, when you watched it together.
    private func add(_ new: [TVEpisode], both: MarkEpisodeBody? = nil) async {
        guard let first = new.first, let last = new.last else { return }
        let before = log
        for ep in new {
            log.watched.insert(ep.diaryKey)
            (log.plays, log.playDates) = EpisodePlays.afterFirstWatch(counts: log.plays, dates: log.playDates, key: ep.diaryKey, at: .now)
            if log.watchedAt[ep.diaryKey] == nil { log.watchedAt[ep.diaryKey] = .now }
            if let name = ep.name { log.names[ep.diaryKey] = name }
        }
        log.onWatchlist = false
        lastLog = LastLog(episodes: new, before: before, rewatching: before.isRewatching, offline: offline && both == nil, both: both)

        let done = Set(new.compactMap(\.season_number)).filter { $0 > 0 && isDone($0) }.max()
        if let done, celebrated.insert(done).inserted {
            finished = done
            Haptics.ripple()
        } else {
            Haptics.thud()
        }
        let what = if both != nil { "Logged for you both" }
            else if let done { "Season \(done) finished" }
            else if new.count > 1 { "\(new.count) episodes logged" }
            else { "Episode \(first.episode_number) logged" }
        let toast = UndoToast(title: what, action: done == nil ? nil : "Share")
        self.toast = toast

        if let both {
            // Theirs moves on now, not when it's this one's turn to save.
            let theirs = pair.move(both, then: next)
            await inLine { [self] in
                do {
                    apply(ShowChange(tracking: try await pair.save(both, orBack: theirs)?.tracking))
                    // With another one waiting, what's on screen is ahead of the server.
                    if waiting <= 1 { await pair.refresh() }
                } catch {
                    putBack(new, before)
                    if self.toast?.id == toast.id { self.toast = nil }
                    Haptics.error()
                    Feedback.failed(PairWords.failed(error))
                    // It may have saved after all.
                    if Outbox.canWait(error), !Outbox.neverLeft(error) { refreshing = Task { await refresh() } }
                }
            }
            return
        }
        let body = batch(new, lastSeen: last)
        await inLine { [self] in
            do {
                let change = try await server.mark(body, before.isRewatching)
                apply(change)
                // Their rating opens once you've watched it too.
                if pair.show(id) != nil { Task { await pair.refresh() } }
                if change.rewatchDone, self.toast?.id == toast.id {
                    lastLog = nil
                    self.toast = UndoToast(title: "Rewatch finished", canUndo: false)
                }
            } catch {
                putBack(new, before)
                if self.toast?.id == toast.id { self.toast = nil }
                Haptics.error()
                Feedback.failed("Couldn't log that. Try again.")
            }
        }
    }

    func undoLast() async {
        guard let last = lastLog else { return }
        lastLog = nil
        toast = nil
        let body = batch(last.episodes, lastSeen: nil)
        if last.offline {
            guard await Outbox.shared.isWaiting(body.subject) else {
                // It has gone, and some may have been in your diary all along.
                Feedback.failed("That's already saved. Tap an episode to change it.")
                refreshing = Task { await refresh() }
                return
            }
        }
        Haptics.seat()
        putBack(last.episodes, last.before)
        await inLine { [self] in
            do {
                if let both = last.both {
                    let undone = try await pair.unwatched(both)
                    apply(ShowChange(tracking: undone.tracking), emptied: last.before.watched.isEmpty)
                    if !undone.both { toast = UndoToast(title: "Taken out of yours. \(pair.name)'s stays.", canUndo: false) }
                } else {
                    apply(try await server.unmark(body, last.rewatching), emptied: last.before.watched.isEmpty)
                }
                // Logging took it off the watchlist and out of Paused.
                if last.before.onWatchlist, let detail { try await DiaryService.addTVWatchlist(detail.idBody) }
                if let status = last.before.tracking?.status, ["paused", "dropped"].contains(status) {
                    log.tracking = try await DiaryService.stopTracking(tvId: id, status: status) ?? log.tracking
                }
            } catch {
                failed("Couldn't undo that. Try again.")
            }
        }
    }

    private func takeBack(_ old: [TVEpisode]) async {
        let before = log
        for ep in old { log.watched.remove(ep.diaryKey) }
        Haptics.seat()
        let body = batch(old, lastSeen: nil)
        await inLine { [self] in
            do {
                apply(try await server.unmark(body, true))
            } catch {
                for ep in old where before.watched.contains(ep.diaryKey) { log.watched.insert(ep.diaryKey) }
                Haptics.error()
                Feedback.failed("Couldn't change that. Try again.")
            }
        }
    }

    /// Only these episodes go back to how they were; anything logged since stays.
    private func putBack(_ gone: [TVEpisode], _ before: ShowLog) {
        for key in gone.map(\.diaryKey) {
            if !before.watched.contains(key) { log.watched.remove(key) }
            log.plays[key] = before.plays[key]
            log.playDates[key] = before.playDates[key]
            log.watchedAt[key] = before.watchedAt[key]
            log.ratings[key] = before.ratings[key]
            log.notes[key] = before.notes[key]
        }
        log.onWatchlist = before.onWatchlist
    }

    // MARK: - One episode, with care

    func log(_ ep: TVEpisode, draft: LogDetailsDraft) async throws {
        guard await upToDate() else { throw URLError(.cannotConnectToHost) }
        let key = ep.diaryKey
        let date = draft.day.date()
        var body = single(ep)
        body.watchedAt = ISODate.string(date)
        body.note = draft.note.isEmpty ? nil : draft.note
        body.rating = draft.rating
        let track = try await DiaryService.markEpisode(body).tracking
        log.watched.insert(key)
        (log.plays, log.playDates) = EpisodePlays.afterFirstWatch(counts: log.plays, dates: log.playDates, key: key, at: date)
        log.watchedAt[key] = date
        log.names[key] = ep.name
        log.ratings[key] = draft.rating.map { $0 * 2 }
        log.notes[key] = draft.note.isEmpty ? nil : draft.note
        log.onWatchlist = false
        apply(ShowChange(tracking: track))
    }

    func edit(_ ep: TVEpisode, draft: LogDetailsDraft) async throws {
        let key = ep.diaryKey
        let original = log.watchedAt[key]
        // Only a changed day is sent, keeping the log's own time of day.
        let newDate = draft.day == original.map({ WatchDay.from($0) }) ?? .today ? nil : draft.day.date(timeOf: original)
        _ = try await DiaryService.updateEpisodeLog(
            tvId: id, season: ep.season_number ?? season, episode: ep.episode_number,
            watchedAt: newDate, note: draft.note,
            rating: draft.ratingChange(from: log.ratings[key].map { $0 / 2 })
        )
        log.ratings[key] = draft.rating.map { $0 * 2 }
        log.notes[key] = draft.note.isEmpty ? nil : draft.note
        if let newDate { log.watchedAt[key] = newDate }
        if newDate != nil, let state = try? await DiaryService.rewatchState(tvId: id) { log.playDates = state.playDates ?? log.playDates }
        save()
    }

    func watchAgain(_ ep: TVEpisode) async {
        Haptics.thud()
        let body = single(ep)
        await inLine { [self] in
            do {
                apply(ShowChange(try await DiaryService.logRewatchEpisode(body)))
                toast = UndoToast(title: "Episode \(ep.episode_number) logged again", canUndo: false)
            } catch { failed("Couldn't log that. Try again.") }
        }
    }

    /// Takes away the latest watch. The first one goes last, with its rating and note.
    func removeWatch(_ ep: TVEpisode) async {
        await peel([ep], "Couldn't remove that. Try again.")
    }

    func unmark(season: Int) async {
        guard await upToDate() else { return }
        guard let all = await catalog([season]) else { return couldntLoad() }
        let old = all.filter { log.watched.contains($0.diaryKey) }
        if log.isRewatching { await takeBack(old) } else { await peel(old, "Couldn't take that season back. Try again.") }
    }

    private func peel(_ old: [TVEpisode], _ message: String) async {
        guard !old.isEmpty else { return }
        Haptics.seat()
        let body = batch(old, lastSeen: nil)
        await inLine { [self] in
            do {
                _ = try await DiaryService.undoEpisodePlayBatch(body)
                log = ShowLog(state: try await DiaryService.tvState(id: id))
                LibraryStore.shared.absorb(log.tracking)
                celebrated = celebrated.filter(isDone)
                save()
            } catch { failed(message) }
        }
    }

    // MARK: - The whole show

    func perform(_ action: ShowAction) async {
        switch action {
        case .markSeason(let n): await mark(season: n)
        case .unmarkSeason(let n): await unmark(season: n)
        case .markShow: await markShow()
        case .startRewatch, .cancelRewatch: await rewatch(action == .startRewatch)
        case .pause, .resume: await pause(action == .pause)
        case .favourite(let on): await favourite(on)
        case .watchlist(let on): await watchlist(on)
        case .share: sheet = .share
        }
    }

    func rate(_ stars: Double) async throws {
        try await DiaryService.rateShow(tvId: id, rating: stars)
        log.tracking = (try? await DiaryService.tracking(for: id)) ?? log.tracking
        save()
    }

    private func rewatch(_ start: Bool) async {
        guard await upToDate(), let detail else { return }
        await inLine { [self] in
            do {
                if start {
                    let res = try await DiaryService.startRewatch(
                        TrackingStartBody(tvId: id, tvTitle: detail.name, tvPosterImage: detail.poster_path),
                        totalEpisodes: detail.number_of_episodes, airedEpisodeCount: detail.number_of_episodes
                    )
                    log.watched = []
                    log.rewatchNumber = res.session?.sessionNumber
                    celebrated = []
                    apply(ShowChange(res))
                    choose(next?.season ?? 1)
                } else {
                    _ = try await DiaryService.cancelRewatch(tvId: id)
                    log = ShowLog(state: try await DiaryService.tvState(id: id))
                    celebrated.formUnion(seasons.map(\.number).filter(isDone))
                    LibraryStore.shared.absorb(log.tracking)
                    save()
                }
                Haptics.seat()
                toast = UndoToast(title: start ? "Rewatch started. Your first run is kept." : "Back to your first run", canUndo: false)
            } catch { failed("Couldn't change the rewatch. Try again.") }
        }
    }

    private func pause(_ on: Bool) async {
        await inLine { [self] in
            do {
                let track = on ? try await DiaryService.stopTracking(tvId: id) : try await DiaryService.resumeTracking(tvId: id)
                apply(ShowChange(tracking: track))
                Haptics.seat()
                toast = UndoToast(title: on ? "Paused. Find it in Library." : "Back in Up next", canUndo: false)
            } catch { failed("Couldn't change that. Try again.") }
        }
    }

    func favourite(_ on: Bool) async {
        guard let detail else { return }
        log.favourite = on
        Haptics.seat()
        do {
            if on { try await DiaryService.addTVFavorite(detail.idBody) } else { try await DiaryService.removeTVFavorite(id: id) }
            save()
        } catch {
            log.favourite = !on
            failed("Couldn't update your favourites. Try again.")
        }
    }

    func watchlist(_ on: Bool) async {
        guard let detail else { return }
        log.onWatchlist = on
        Haptics.seat()
        do {
            if on { try await DiaryService.addTVWatchlist(detail.idBody) } else { try await DiaryService.removeTVWatchlist(id: id) }
            save()
        } catch {
            log.onWatchlist = !on
            failed("Couldn't update your watchlist. Try again.")
        }
    }

    // MARK: - Helpers

    /// Saves run one after another, so two quick taps can't cross on the server.
    private func inLine(_ work: @escaping @MainActor () async -> Void) async {
        waiting += 1
        let before = line
        let task = Task {
            await before?.value
            await work()
            waiting -= 1
        }
        line = task
        await task.value
    }

    private func apply(_ change: ShowChange, emptied: Bool = false) {
        if let track = change.tracking {
            log.tracking = track
            LibraryStore.shared.absorb(track)
        } else if emptied {
            log.tracking = nil
        }
        // More taps on the way know better than this answer.
        if waiting <= 1 {
            if let plays = change.plays { log.plays = plays }
            if let dates = change.playDates { log.playDates = dates }
        }
        save()
    }

    private func failed(_ message: String) {
        Haptics.error()
        Feedback.failed(message)
        // We can't be sure what the server kept, so ask.
        refreshing = Task { await refresh() }
    }

    private func after(_ ep: TVEpisode?) -> TVEpisode? {
        guard let ep, let season = ep.season_number else { return nil }
        return episodes[season]?.first { $0.episode_number > ep.episode_number && !log.watched.contains($0.diaryKey) }
    }

    /// The server works out what's next from TMDB; ours is only a fallback.
    private func batch(_ list: [TVEpisode], lastSeen: TVEpisode?) -> BatchEpisodesBody {
        let later = after(lastSeen)
        return BatchEpisodesBody(
            tvId: id,
            episodes: list.map {
                EpisodeRef(seasonNumber: $0.season_number ?? season, episodeNumber: $0.episode_number, runtimeMinutes: $0.runtime,
                           episodeName: $0.name, tmdbEpisodeId: String($0.id))
            },
            tvTitle: detail?.name, tvPosterImage: detail?.poster_path, tvBackdropImage: detail?.backdrop_path,
            totalEpisodes: detail?.number_of_episodes, airedEpisodeCount: detail?.number_of_episodes,
            nextSeason: later?.season_number, nextEpisode: later?.episode_number, nextEpisodeName: later?.name
        )
    }

    private func single(_ ep: TVEpisode) -> MarkEpisodeBody {
        let later = after(ep)
        return MarkEpisodeBody(
            tvId: id, seasonNumber: ep.season_number ?? season, episodeNumber: ep.episode_number, runtimeMinutes: ep.runtime,
            episodeName: ep.name, tvTitle: detail?.name, tvPosterImage: detail?.poster_path,
            totalEpisodes: detail?.number_of_episodes, airedEpisodeCount: detail?.number_of_episodes,
            nextSeason: later?.season_number, nextEpisode: later?.episode_number, nextEpisodeName: later?.name
        )
    }
}

private extension TVDetail {
    var idBody: TVIdBody { TVIdBody(tvId: String(id), tvTitle: name, tvPosterImage: poster_path) }
}
