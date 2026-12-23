import Foundation
import Observation

/// What you're in the middle of and what you've saved: one tap logs it, one tap takes the last one back.
/// Home, Up next and tonight's pick all share one of these, so a log in one place shows in all of them.
@MainActor
@Observable
final class UpNextModel {
    typealias Toast = UndoToast

    private enum LastLog {
        case episode(index: Int, item: UpNextItem, body: MarkEpisodeBody, together: Bool)
        case film(index: Int, film: FavoriteMovieDoc, clientId: String)
    }

    private(set) var items: [UpNextItem]
    private(set) var films: [FavoriteMovieDoc]
    private(set) var marking: Set<String> = []
    private(set) var justMarked: Set<String> = []
    var toast: Toast?
    var errorMessage: String?
    /// You're both on this one: did you watch it together?
    var ask: UpNextItem?

    @ObservationIgnored private let markAction: (TrackingRecord) async throws -> EpisodeMarker.Result
    @ObservationIgnored private let undoAction: (MarkEpisodeBody) async throws -> Void
    @ObservationIgnored private let previewAction: (UpNextItem) async -> UpNextItem?
    @ObservationIgnored private let logFilmAction: (FavoriteMovieDoc, _ clientId: String) async throws -> Void
    @ObservationIgnored private let undoFilmAction: (FavoriteMovieDoc, _ clientId: String) async throws -> Void
    @ObservationIgnored private let pair: PairStore
    @ObservationIgnored var onChange: () -> Void
    @ObservationIgnored private var lastLog: LastLog?
    /// Rows already showing the episode after the one being saved.
    @ObservationIgnored private var ahead: Set<String> = []
    /// Taps on that next episode, made while the first was still saving, and whether each was for the two of you.
    @ObservationIgnored private var waiting: [String: [Bool]] = [:]

    init(
        items: [UpNextItem] = [],
        films: [FavoriteMovieDoc] = [],
        mark: @escaping (TrackingRecord) async throws -> EpisodeMarker.Result,
        undo: @escaping (MarkEpisodeBody) async throws -> Void,
        preview: @escaping (UpNextItem) async -> UpNextItem? = { _ in nil },
        logFilm: @escaping (FavoriteMovieDoc, _ clientId: String) async throws -> Void = { _, _ in },
        undoFilm: @escaping (FavoriteMovieDoc, _ clientId: String) async throws -> Void = { _, _ in },
        pair: PairStore = .shared,
        onChange: @escaping () -> Void = {}
    ) {
        self.items = items
        self.films = films
        self.markAction = mark
        self.undoAction = undo
        self.previewAction = preview
        self.logFilmAction = logFilm
        self.undoFilmAction = undoFilm
        self.pair = pair
        self.onChange = onChange
    }

    func replace(_ items: [UpNextItem], films: [FavoriteMovieDoc]) {
        guard marking.isEmpty else { return }
        self.items = items
        self.films = films
    }

    func isDone(_ candidate: TonightCandidate) -> Bool {
        switch candidate.source {
        case .episode(let item): justMarked.contains(item.id)
        case .film(let film): justMarked.contains(Self.key(film))
        }
    }

    func log(_ candidate: TonightCandidate, together: Bool = false) async {
        // A double tap would put the next episode in their diary too.
        if together, isDone(candidate) { return }
        switch candidate.source {
        case .episode(let item): if together { await mark(item, together: true) } else { await tap(item) }
        case .film(let film): await log(film)
        }
    }

    // MARK: - Episodes

    /// Logs it, or asks who watched when it's the one you're both on.
    func tap(_ item: UpNextItem) async {
        if pair.isInStep(item.id, next: item.track.showProgress.next) { ask = item } else { await mark(item) }
    }

    /// Dropped when the row has moved on since we asked.
    func answer(_ asked: UpNextItem, both: Bool) async {
        guard let index = index(of: asked.id), let next = asked.track.showProgress.next,
              next.isSame(as: items[index].track.showProgress.next) else { return }
        await mark(asked, together: both)
    }

    func mark(_ item: UpNextItem, together: Bool = false) async {
        let id = item.id
        guard let index = index(of: id) else { return }
        if marking.contains(id) {
            // The row hasn't moved on yet, so this is the same episode tapped twice.
            guard ahead.contains(id) else { return }
            Haptics.thud()
            waiting[id, default: []].append(together)
            await advance(id)
            return
        }
        marking.insert(id)
        defer {
            marking.remove(id)
            ahead.remove(id)
            waiting[id] = nil
        }
        Haptics.thud()
        var saved = items[index], together = together
        await advance(id)
        while true {
            do {
                let result = together ? try await markBoth(saved.track) : try await markAction(saved.track)
                let before = saved
                let finished = result.updated?.status == "completed"
                saved = settled(result.updated ?? advanced(saved.track, by: result.body))
                lastLog = result.added ? .episode(index: index, item: before, body: result.body, together: together) : nil
                if !finished, saved.track.showProgress.next != nil, let more = waiting[id]?.first {
                    waiting[id]?.removeFirst()
                    together = more
                    continue
                }
                if let i = self.index(of: id) {
                    if finished { items.remove(at: i) } else { items[i] = saved }
                }
                if !justMarked.contains(id) { flash(id) }
                if together, result.added { toast = Toast(title: "Logged for you both") } else { announce(before, result, finished: finished) }
                onChange()
            } catch {
                if let i = self.index(of: id) { items[i] = saved }
                justMarked.remove(id)
                Haptics.error()
                errorMessage = together ? PairWords.failed(error) : "Couldn’t log that. Try again."
                // It may have saved after all.
                if together, Outbox.canWait(error), !Outbox.neverLeft(error) { onChange() }
            }
            return
        }
    }

    private func markBoth(_ track: TrackingRecord) async throws -> EpisodeMarker.Result {
        let body = try await EpisodeMarker.nextBody(track)
        let later = body.nextSeason.flatMap { season in body.nextEpisode.map { EpisodePointer(season: season, episode: $0, name: body.nextEpisodeName) } }
        let answer = try await pair.watched(body, then: later)
        return .init(body: body, updated: answer?.tracking, added: answer?.added ?? true)
    }

    /// Moves the row to the next episode now; the save confirms it, or we put it back.
    private func advance(_ id: String) async {
        guard let i = index(of: id), let next = await previewAction(items[i]), let now = index(of: id) else {
            ahead.remove(id)
            return
        }
        items[now] = next
        ahead.insert(id)
        flash(id)
    }

    /// Keeps the air date and length the row already worked out for this same episode.
    private func settled(_ track: TrackingRecord) -> UpNextItem {
        if let shown = index(of: track.tvId).map({ items[$0] }),
           shown.track.nextSeason == track.nextSeason, shown.track.nextEpisode == track.nextEpisode {
            return UpNextItem(track: track, nextAirDate: shown.nextAirDate, nextRuntime: shown.nextRuntime)
        }
        return UpNextItem(track: track)
    }

    private func announce(_ item: UpNextItem, _ result: EpisodeMarker.Result, finished: Bool) {
        let title = item.track.tvTitle ?? "that show"
        if !result.added {
            toast = Toast(title: "\(title), S\(result.body.seasonNumber) E\(result.body.episodeNumber) was already in your diary", canUndo: false)
        } else if finished {
            toast = Toast(title: "Finished \(title).")
            Haptics.ripple()
        } else {
            toast = Toast(title: "Logged \(title), S\(result.body.seasonNumber) E\(result.body.episodeNumber)")
            if let next = result.updated?.nextSeason, next > result.body.seasonNumber { Haptics.ripple() }
        }
    }

    // MARK: - Films

    private static func key(_ film: FavoriteMovieDoc) -> String { "movie-\(film.movieId)" }

    private func log(_ film: FavoriteMovieDoc) async {
        let key = Self.key(film)
        guard !marking.contains(key), films.contains(where: { $0.movieId == film.movieId }) else { return }
        marking.insert(key)
        defer { marking.remove(key) }
        Haptics.thud()
        justMarked.insert(key)
        defer { justMarked.remove(key) }
        do {
            // Long enough to see the check land before the next pick slides in.
            async let seen: Void? = try? Task.sleep(for: .milliseconds(600))
            let clientId = UUID().uuidString.lowercased()
            try await logFilmAction(film, clientId)
            _ = await seen
            guard let index = films.firstIndex(where: { $0.movieId == film.movieId }) else { return }
            films.remove(at: index)
            lastLog = .film(index: index, film: film, clientId: clientId)
            toast = Toast(title: "Logged \(film.movieTitle ?? "that film")")
            onChange()
        } catch {
            Haptics.error()
            errorMessage = "Couldn’t log that. Try again."
        }
    }

    // MARK: - Undo

    func undoLast() async {
        guard let last = lastLog else { return }
        lastLog = nil
        toast = nil
        Haptics.seat()
        do {
            switch last {
            case .episode(let index, let item, let body, let together):
                if together {
                    if try await !pair.unwatched(body).both { toast = Toast(title: "Taken out of yours. \(pair.name)'s stays.", canUndo: false) }
                } else {
                    try await undoAction(body)
                }
                if let i = self.index(of: item.id) { items[i] = item } else { items.insert(item, at: min(index, items.count)) }
            case .film(let index, let film, let clientId):
                try await undoFilmAction(film, clientId)
                films.insert(film, at: min(index, films.count))
            }
            onChange()
        } catch {
            Haptics.error()
            errorMessage = "Couldn’t undo that. Try again."
        }
    }

    // MARK: - Helpers

    private func index(of id: String) -> Int? { items.firstIndex { $0.id == id } }

    private func flash(_ id: String) {
        justMarked.insert(id)
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            justMarked.remove(id)
        }
    }

    private func advanced(_ t: TrackingRecord, by body: MarkEpisodeBody) -> TrackingRecord {
        let watched = EpisodePointer(season: body.seasonNumber, episode: body.episodeNumber)
        let next = body.nextSeason.flatMap { season in
            body.nextEpisode.map { EpisodePointer(season: season, episode: $0, name: body.nextEpisodeName) }
        }
        return EpisodeMarker.advanced(t, watched: watched, next: next)
    }
}

extension UpNextModel {
    /// The one Home uses: saves to the diary for real.
    static func live() -> UpNextModel {
        UpNextModel(
            mark: { try await EpisodeMarker.markNext(track: $0) },
            undo: { try await EpisodeMarker.undo($0) },
            preview: { await EpisodeMarker.preview($0) },
            logFilm: { try await DiaryService.addMovieWatched($0.idBody, clientId: $1) },
            undoFilm: {
                try await DiaryService.removeMovieWatched(id: $0.movieId, clientId: $1)
                // Logging a film takes it off the watchlist, so put it back.
                try await DiaryService.addMovieWatchlist($0.idBody)
            }
        )
    }
}

private extension FavoriteMovieDoc {
    var idBody: MovieIdBody {
        MovieIdBody(movieId: movieId, movieTitle: movieTitle, moviePosterImage: posterPath, movieRuntime: runtime.map(String.init))
    }
}

enum UpNextSort: String, CaseIterable {
    case recent = "Recent", nearlyDone = "Nearly done", justStarted = "Just started"

    /// Shows we don't know the length of go last.
    func apply(_ items: [UpNextItem]) -> [UpNextItem] {
        func share(_ item: UpNextItem) -> Double? {
            let progress = item.track.showProgress
            return progress.total > 0 ? progress.fraction : nil
        }
        switch self {
        case .recent: return items
        case .nearlyDone: return items.sorted { (share($0) ?? -1) > (share($1) ?? -1) }
        case .justStarted: return items.sorted { (share($0) ?? 2) < (share($1) ?? 2) }
        }
    }
}
