import Foundation
import Observation

/// One film: what it is, every time you've watched it, and what you can do about it.
@MainActor
@Observable
final class FilmModel {
    enum Sheet: Identifiable, Hashable {
        case new(pickDay: Bool), edit(FilmPlay), share

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let play): play.id
            case .share: "share"
            }
        }
    }

    private struct Saved: Codable {
        let detail: MovieDetail
        let plays: [FilmPlay]
        let count: Int
        let favourite: Bool
        let onWatchlist: Bool
    }

    let id: Int
    private(set) var detail: MovieDetail?
    /// Every dated watch, newest first.
    private(set) var plays: [FilmPlay] = []
    private(set) var count = 0
    private(set) var favourite = false
    private(set) var onWatchlist = false
    private(set) var loading = true
    private(set) var error: String?
    private(set) var logging = false
    /// What your diary says is known, so the buttons can't be wrong.
    private(set) var ready = false
    var toast: UndoToast?
    var sheet: Sheet?

    @ObservationIgnored private var lastLog: (play: String, wasOnWatchlist: Bool)?
    /// Whose diary this is, so a late answer is never saved into someone else's.
    @ObservationIgnored private let owner = APIClient.shared.owner

    init(id: Int) { self.id = id }

    private var key: String { String(id) }
    private var cacheKey: String { "film.\(id)" }
    private var body: MovieIdBody {
        MovieIdBody(movieId: key, movieTitle: detail?.title, moviePosterImage: detail?.poster_path, movieRuntime: detail?.runtime.map(String.init))
    }

    func load() async {
        if detail == nil, let saved = ResponseCache.load(Saved.self, key: cacheKey) {
            detail = saved.detail
            (plays, count, favourite, onWatchlist, ready) = (saved.plays, saved.count, saved.favourite, saved.onWatchlist, true)
        }
        loading = true
        defer { loading = false }
        do {
            try await Outbox.shared.settle()
            async let film = TMDBService.movieDetail(id: id)
            async let state = DiaryService.movieState(id: key)
            let (fresh, mine) = try await (film, state)
            guard !logging else { return }
            detail = fresh
            favourite = mine.favorited ?? false
            onWatchlist = mine.watchlisted ?? false
            show(mine.watched?.plays, mine.watched?.watchCount)
            ready = true
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }

    private func show(_ plays: [FilmPlay]?, _ count: Int?) {
        if let plays { self.plays = plays }
        self.count = count ?? self.plays.count
        guard let detail, owner == APIClient.shared.owner else { return }
        ResponseCache.store(Saved(detail: detail, plays: self.plays, count: self.count, favourite: favourite, onWatchlist: onWatchlist), key: cacheKey)
    }

    // MARK: - Watching

    /// Logs it today. Pressing it again is another watch.
    func watched() async {
        guard !logging else { return }
        logging = true
        defer { logging = false }
        Haptics.thud()
        count += 1
        do {
            try await add(LogDetailsDraft())
            toast = UndoToast(title: "Logged today", canUndo: lastLog != nil, action: lastLog == nil ? nil : "Rate it")
        } catch {
            count -= 1
            failed("Couldn't log that. Try again.")
        }
    }

    func add(_ draft: LogDetailsDraft) async throws {
        let was = onWatchlist
        let res = try await DiaryService.addMovieWatched(
            body, rating: draft.rating, watchedAt: draft.day == .today ? nil : draft.day.date(), note: draft.note.isEmpty ? nil : draft.note
        )
        onWatchlist = false
        lastLog = res.playId.map { ($0, was) }
        if let id = res.playId, id.hasPrefix(DiaryService.waitingPlay) {
            let play = FilmPlay(id: id, watchedAt: res.watchedAt, note: draft.note.isEmpty ? nil : draft.note, rating: res.rating, isRewatch: !plays.isEmpty)
            show(([play] + plays).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }, nil)
        } else {
            show(res.plays, res.watchCount)
        }
    }

    func edit(_ play: FilmPlay, _ draft: LogDetailsDraft) async throws {
        // Only a changed day is sent, and it keeps the log's own time of day.
        let day = play.date.map { WatchDay.from($0) } ?? .today
        let moved = draft.day == day ? nil : draft.day.date(timeOf: play.date)
        if let res = try await DiaryService.updateFilmPlay(
            playId: play.id, watchedAt: moved, note: draft.note, rating: draft.ratingChange(from: play.stars)
        ) {
            show(res.plays, res.watchCount)
        } else {
            let changed = FilmPlay(id: play.id, watchedAt: moved.map(ISODate.string) ?? play.watchedAt, note: draft.note,
                                   rating: draft.rating.map { $0 * 2 }, isRewatch: play.isRewatch)
            show(plays.map { $0.id == play.id ? changed : $0 }, count)
        }
    }

    func undoLast() async {
        guard let last = lastLog else { return }
        lastLog = nil
        toast = nil
        await remove(play: last.play)
        if last.wasOnWatchlist { await setWatchlist(true) }
    }

    func rateLast() {
        guard let last = lastLog, let play = plays.first(where: { $0.id == last.play }) else { return }
        toast = nil
        sheet = .edit(play)
    }

    func remove(play: String) async {
        Haptics.seat()
        let before = (plays, count)
        show(plays.filter { $0.id != play }, max(0, count - 1))
        do {
            if play.hasPrefix(DiaryService.waitingPlay) {
                try await DiaryService.removeMovieWatched(id: key, clientId: String(play.dropFirst(DiaryService.waitingPlay.count)))
            } else {
                try await DiaryService.removeLog(kind: "film", id: play, mediaId: key)
            }
        } catch {
            show(before.0, before.1)
            failed("Couldn't remove that. Try again.")
        }
    }

    // MARK: - Lists

    func toggleFavourite() async {
        let on = !favourite
        favourite = on
        Haptics.seat()
        do {
            if on { try await DiaryService.addMovieFavorite(body) } else { try await DiaryService.removeMovieFavorite(id: key) }
            show(nil, count)
        } catch {
            favourite = !on
            failed("Couldn't update your favourites. Try again.")
        }
    }

    func setWatchlist(_ on: Bool) async {
        onWatchlist = on
        Haptics.seat()
        do {
            if on { try await DiaryService.addMovieWatchlist(body) } else { try await DiaryService.removeMovieWatchlist(id: key) }
            show(nil, count)
        } catch {
            onWatchlist = !on
            failed("Couldn't update your watchlist. Try again.")
        }
    }

    private func failed(_ message: String) {
        Haptics.error()
        Feedback.failed(message)
    }
}
