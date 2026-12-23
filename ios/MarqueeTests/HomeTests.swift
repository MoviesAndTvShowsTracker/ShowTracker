import XCTest
@testable import Marquee

@MainActor
final class HomeTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    private var today: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 12))! }

    private func item(_ id: String, air: String? = nil, status: String = "watching") -> UpNextItem {
        UpNextItem(track: TrackingRecord(tvId: id, status: status, tvTitle: "Show \(id)", nextSeason: 1, nextEpisode: 5), nextAirDate: air)
    }

    private func body(_ id: String) -> MarkEpisodeBody {
        MarkEpisodeBody(tvId: id, seasonNumber: 1, episodeNumber: 5, runtimeMinutes: nil, episodeName: nil,
                        tvTitle: nil, tvPosterImage: nil, nextSeason: 1, nextEpisode: 6)
    }

    /// The same show, one episode on.
    private func advance(_ t: TrackingRecord) -> TrackingRecord {
        let n = t.nextEpisode ?? 1
        return EpisodeMarker.advanced(t, watched: EpisodePointer(season: 1, episode: n), next: EpisodePointer(season: 1, episode: n + 1))
    }

    func testSecondTapOnTheNextEpisodeIsKept() async throws {
        var saved: [Int] = []
        let model = UpNextModel(
            items: [item("1")],
            mark: { track in
                try await Task.sleep(for: .milliseconds(60))
                saved.append(track.nextEpisode ?? 0)
                return .init(body: self.body(track.tvId), updated: self.advance(track))
            },
            undo: { _ in },
            preview: { UpNextItem(track: self.advance($0.track)) }
        )
        let first = Task { await model.mark(model.items[0]) }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(model.items[0].track.nextEpisode, 6)
        await model.mark(model.items[0])
        XCTAssertEqual(model.items[0].track.nextEpisode, 7)
        await first.value
        XCTAssertEqual(saved, [5, 6])
        XCTAssertEqual(model.items[0].track.nextEpisode, 7)
    }

    func testASecondSaveFailingKeepsTheFirst() async throws {
        var calls = 0
        let model = UpNextModel(
            items: [item("1")],
            mark: { track in
                calls += 1
                try await Task.sleep(for: .milliseconds(60))
                if calls == 2 { throw APIError.empty }
                return .init(body: self.body(track.tvId), updated: self.advance(track))
            },
            undo: { _ in },
            preview: { UpNextItem(track: self.advance($0.track)) }
        )
        let first = Task { await model.mark(model.items[0]) }
        try await Task.sleep(for: .milliseconds(20))
        await model.mark(model.items[0])
        await first.value
        XCTAssertEqual(model.items[0].track.nextEpisode, 6)
        XCTAssertNotNil(model.errorMessage)
    }

    func testUndoTakesBackOnlyTheLastLog() async {
        var undone: [String] = []
        let model = UpNextModel(
            items: [item("1"), item("2")],
            mark: { .init(body: self.body($0.tvId), updated: self.advance($0)) },
            undo: { undone.append($0.tvId) }
        )
        await model.mark(model.items[0])
        await model.mark(model.items[1])
        await model.undoLast()
        await model.undoLast()
        XCTAssertEqual(undone, ["2"])
        XCTAssertEqual(model.items.map(\.track.nextEpisode), [6, 5])
    }

    func testOneLoggedSomewhereElseHasNoUndo() async {
        var undone = 0
        let model = UpNextModel(
            items: [item("1")],
            mark: { .init(body: self.body($0.tvId), updated: self.advance($0), added: false) },
            undo: { _ in undone += 1 }
        )
        await model.mark(model.items[0])
        XCTAssertEqual(model.toast?.canUndo, false)
        XCTAssertEqual(model.toast?.title, "Show 1, S1 E5 was already in your diary")
        await model.undoLast()
        XCTAssertEqual(undone, 0)
        XCTAssertEqual(model.items[0].track.nextEpisode, 6)
    }

    func testALogNeverWaitsForTheEpisodeList() {
        let track = item("1").track
        let next = EpisodePointer(season: 1, episode: 5, name: "Five")
        let body = EpisodeMarker.body(track: track, next: next, season: nil)
        XCTAssertEqual([body.seasonNumber, body.episodeNumber], [1, 5])
        XCTAssertNil(body.nextEpisode, "the server says what's next")
        XCTAssertFalse(body.clientId.isEmpty)
    }

    func testLoggingTonightsPickMovesTheSameShowInUpNext() async {
        let model = UpNextModel(
            items: [UpNextItem(track: item("1").track, nextAirDate: nil, nextRuntime: 50)],
            mark: { .init(body: self.body($0.tvId), updated: self.advance($0)) },
            undo: { _ in }
        )
        let pick = TonightPicker.candidates(feed: HomeFeed(upNext: model.items), today: today, calendar: cal)[0]
        await model.log(pick)
        XCTAssertEqual(model.items[0].track.nextEpisode, 6)
    }

    func testLoggingAFilmTakesItOffTheListAndUndoPutsItBack() async {
        let film = FavoriteMovieDoc(movieId: "7", movieTitle: "Heat", moviePost: nil, moviePosterImage: nil, movieImage: nil, runtime: 170)
        var calls: [String] = []
        var log = ""
        let model = UpNextModel(
            films: [film],
            mark: { _ in throw APIError.empty },
            undo: { _ in },
            logFilm: { calls.append("log \($0.movieId)"); log = $1 },
            undoFilm: { calls.append("undo \($0.movieId)"); XCTAssertEqual($1, log, "that very log, not the newest") }
        )
        await model.log(TonightPicker.candidates(feed: HomeFeed(films: model.films), today: today, calendar: cal)[0])
        XCTAssertEqual(model.films.count, 0)
        XCTAssertEqual(model.toast?.title, "Logged Heat")
        await model.undoLast()
        XCTAssertEqual(model.films.map(\.movieId), ["7"])
        XCTAssertEqual(calls, ["log 7", "undo 7"])
    }

    func testUpNextSorts() {
        func show(_ id: String, _ watched: Int, of total: Int?) -> UpNextItem {
            UpNextItem(track: TrackingRecord(tvId: id, status: "watching", nextSeason: 1, nextEpisode: 5, watchedEpisodeCount: watched, totalEpisodes: total))
        }
        let list = [show("half", 5, of: 10), show("unknown", 3, of: nil), show("nearly", 9, of: 10), show("new", 1, of: 10), show("half2", 10, of: 20)]
        XCTAssertEqual(UpNextSort.recent.apply(list).map(\.id), list.map(\.id))
        XCTAssertEqual(UpNextSort.nearlyDone.apply(list).map(\.id), ["nearly", "half", "half2", "new", "unknown"])
        XCTAssertEqual(UpNextSort.justStarted.apply(list).map(\.id), ["new", "half", "half2", "nearly", "unknown"])
        XCTAssertEqual(UpNextSort.recent.apply([]).count, 0)
    }

    func testTwoHundredShowsStayQuick() {
        let many = (0..<200).map { UpNextItem(track: TrackingRecord(tvId: "\($0)", status: "watching", nextSeason: 1, nextEpisode: 5, watchedEpisodeCount: $0, totalEpisodes: 200), nextRuntime: 20 + $0 % 60) }
        let start = Date()
        let all = TonightPicker.candidates(feed: HomeFeed(upNext: many), today: today, calendar: cal)
        for minutes in stride(from: 30, through: 180, by: 5) { _ = TonightPicker.result(minutes: minutes, from: all) }
        XCTAssertEqual(all.count, 200)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
    }

    func testTrailing() {
        XCTAssertEqual(HomeFeedLogic.trailing(for: item("1"), today: today, calendar: cal), .mark)
        XCTAssertEqual(HomeFeedLogic.trailing(for: item("1", air: "2026-11-24"), today: today, calendar: cal), .mark)
        XCTAssertEqual(HomeFeedLogic.trailing(for: item("1", air: "2026-11-25"), today: today, calendar: cal), .airs("Tomorrow"))
        XCTAssertEqual(HomeFeedLogic.trailing(for: item("1", air: "2026-11-27"), today: today, calendar: cal), .airs("In 3 days"))
        XCTAssertEqual(HomeFeedLogic.trailing(for: item("1", status: "rewatching"), today: today, calendar: cal), .chevron)
    }

    func testSecondMarkWhileInFlightIsIgnoredAndUndoRestores() async {
        var calls = 0
        var undone: [String] = []
        let model = UpNextModel(
            items: [item("1"), item("2"), item("3")],
            mark: { track in
                calls += 1
                try await Task.sleep(for: .milliseconds(50))
                return .init(body: self.body(track.tvId), updated: TrackingRecord(tvId: track.tvId, status: "completed"))
            },
            undo: { undone.append($0.tvId) }
        )
        async let a: Void = model.mark(model.items[1])
        async let b: Void = model.mark(model.items[1])
        _ = await (a, b)
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(model.items.map(\.id), ["1", "3"])
        XCTAssertEqual(model.toast?.title, "Finished Show 2.")

        await model.undoLast()
        XCTAssertEqual(undone, ["2"])
        XCTAssertEqual(model.items.map(\.id), ["1", "2", "3"])
        XCTAssertNil(model.toast)
    }

    func testRowAdvancesBeforeServerAndRollsBackOnFailure() async {
        var seenDuringMark: Int?
        var model: UpNextModel!
        model = UpNextModel(
            items: [item("1")],
            mark: { _ in
                seenDuringMark = model.items[0].track.nextEpisode
                throw APIError.empty
            },
            undo: { _ in },
            preview: { UpNextItem(track: self.advance($0.track)) }
        )
        await model.mark(model.items[0])
        XCTAssertEqual(seenDuringMark, 6)
        XCTAssertEqual(model.items[0].track.nextEpisode, 5)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.toast)
    }

    func testNoInventedNextEpisode() {
        // Watched the finale; the server says nothing is next. Never "S1E9" or "S2E1".
        let done = TrackingRecord(tvId: "1", status: "watching", lastSeason: 1, lastEpisode: 8, watchedEpisodeCount: 8)
        XCTAssertNil(ShowProgress.from(track: done).next)
        let counted = TrackingRecord(tvId: "1", status: "watching", watchedEpisodeCount: 3)
        XCTAssertNil(ShowProgress.from(track: counted).next)
        // A new show still starts at S1E1.
        let fresh = TrackingRecord(tvId: "1", status: "watching")
        XCTAssertEqual(ShowProgress.from(track: fresh).next, EpisodePointer(season: 1, episode: 1))
    }

    func testCaughtUpOnAiringSeasonIsNotFinished() {
        // Dexter: 14 aired and watched, 20 listed, S2E5 airs in 5 days.
        let track = TrackingRecord(tvId: "1", status: "watching", nextSeason: 2, nextEpisode: 5,
                                   lastSeason: 2, lastEpisode: 4, watchedEpisodeCount: 14,
                                   totalEpisodes: 20, airedEpisodeCount: 14)
        let progress = ShowProgress.from(track: track)
        XCTAssertFalse(progress.isComplete)
        XCTAssertEqual(progress.next, EpisodePointer(season: 2, episode: 5))
        let item = UpNextItem(track: track, nextAirDate: "2026-11-29")
        XCTAssertEqual(HomeFeedLogic.trailing(for: item, today: today, calendar: cal), .airs("In 5 days"))
        let far = UpNextItem(track: track, nextAirDate: "2026-12-10")
        XCTAssertEqual(HomeFeedLogic.trailing(for: far, today: today, calendar: cal), .airs("Dec 10"))
    }

    func testNoMarkButtonWithoutNextEpisode() {
        let caughtUp = UpNextItem(track: TrackingRecord(tvId: "1", status: "watching", lastSeason: 1, lastEpisode: 8, watchedEpisodeCount: 8), nextAirDate: nil)
        XCTAssertEqual(HomeFeedLogic.trailing(for: caughtUp, today: today, calendar: cal), .chevron)
    }

    func testLaterInSeasonNeverCrossesSeasons() {
        func ep(_ n: Int) -> TVEpisode {
            TVEpisode(id: n, name: "E\(n)", overview: nil, still_path: nil, episode_number: n, season_number: 1, runtime: nil, air_date: nil)
        }
        let season = [ep(1), ep(2), ep(3)]
        XCTAssertEqual(EpisodeMarker.laterInSeason(after: EpisodePointer(season: 1, episode: 2), seasonEpisodes: season),
                       EpisodePointer(season: 1, episode: 3, name: "E3"))
        XCTAssertNil(EpisodeMarker.laterInSeason(after: EpisodePointer(season: 1, episode: 3), seasonEpisodes: season))
        XCTAssertNil(EpisodeMarker.laterInSeason(after: EpisodePointer(season: 2, episode: 1), seasonEpisodes: nil))
    }

    func testFallbackOnlyOn404() {
        XCTAssertTrue(HomeService.shouldFallback(APIError.server(message: "x", status: 404)))
        XCTAssertFalse(HomeService.shouldFallback(APIError.server(message: "x", status: 500)))
        XCTAssertFalse(HomeService.shouldFallback(APIError.unauthorized))
    }

    // MARK: - With someone

    private final class Both { var watched: [MarkEpisodeBody] = []; var undone: [MarkEpisodeBody] = [] }

    /// Sam shares show 1 and is on `theirs`. Show 2 is only yours.
    private func pair(_ both: Both, theirs: Int = 5, fails: Bool = false, keepsTheirs: Bool = false) -> PairStore {
        let shared = PairShow(tvId: "1", title: "Show 1", poster: nil, sharing: .both,
                              mine: PairPlace(next: EpisodePointer(season: 1, episode: 5), seen: (1..<5).map { "1-\($0)" }),
                              theirs: PairPlace(next: EpisodePointer(season: 1, episode: theirs), seen: (1..<theirs).map { "1-\($0)" }))
        let pair = Pair(status: .on, name: "Sam", shows: [shared])
        return PairStore(pair: pair, server: PairServer(
            load: { throw APIError.empty }, send: { _, _ in pair }, preview: { _ in throw APIError.empty },
            watched: { body in
                if fails { throw APIError.server(message: "Sam is on S1 E9.", status: 409) }
                both.watched.append(body)
                return TrackingShowResponse(success: true, tracking: TrackingRecord(tvId: body.tvId, status: "watching", tvTitle: "Show 1", nextSeason: 1, nextEpisode: body.episodeNumber + 1))
            },
            unwatched: { body in both.undone.append(body); return (!keepsTheirs, nil) }
        ))
    }

    private func home(_ pair: PairStore, solo: @escaping (TrackingRecord) -> Void = { _ in }, undo: @escaping (MarkEpisodeBody) -> Void = { _ in }) -> UpNextModel {
        UpNextModel(
            items: [item("1"), item("2")],
            mark: { solo($0); return .init(body: self.body($0.tvId), updated: self.advance($0)) },
            undo: { undo($0) },
            preview: { UpNextItem(track: self.advance($0.track)) },
            pair: pair
        )
    }

    func testAShowYoureInStepOnAsksAndTheRestDont() async {
        var solo: [String] = []
        let model = home(pair(Both()), solo: { solo.append($0.tvId) })
        await model.tap(model.items[1])
        XCTAssertNil(model.ask)
        XCTAssertEqual(solo, ["2"])
        await model.tap(model.items[0])
        XCTAssertEqual(model.ask?.id, "1")
        XCTAssertEqual(solo, ["2"], "nothing is logged until you say who watched")
        await model.answer(model.items[0], both: false)
        XCTAssertEqual(solo, ["2", "1"])
        let apart = home(pair(Both(), theirs: 7))
        await apart.tap(apart.items[0])
        XCTAssertNil(apart.ask, "they're ahead, so this one is yours")
    }

    func testWatchingTogetherGoesToBothAndUndoTakesBothBack() async {
        var solo = 0, undone = 0
        let both = Both(), model = home(pair(both), solo: { _ in solo += 1 }, undo: { _ in undone += 1 })
        await model.answer(model.items[0], both: true)
        XCTAssertEqual(both.watched.map(\.episodeNumber), [5])
        XCTAssertEqual(solo, 0)
        XCTAssertEqual(model.items[0].track.nextEpisode, 6)
        XCTAssertEqual(model.toast?.title, "Logged for you both")
        await model.undoLast()
        XCTAssertEqual(both.undone.map(\.clientId), both.watched.map(\.clientId))
        XCTAssertEqual(undone, 0)
        XCTAssertEqual(model.items[0].track.nextEpisode, 5)
        XCTAssertNil(model.toast)
    }

    func testUndoingAtHomeSaysWhenTheirsStays() async {
        let model = home(pair(Both(), keepsTheirs: true))
        await model.answer(model.items[0], both: true)
        await model.undoLast()
        XCTAssertEqual(model.toast?.title, "Taken out of yours. Sam's stays.")
        XCTAssertEqual(model.toast?.canUndo, false)
    }

    func testANoFromTheServerPutsTheRowBackAndSaysWhy() async {
        let model = home(pair(Both(), fails: true))
        await model.answer(model.items[0], both: true)
        XCTAssertEqual(model.items[0].track.nextEpisode, 5)
        XCTAssertEqual(model.errorMessage, "Sam is on S1 E9.")
        XCTAssertNil(model.toast)
    }

    func testAnAnswerAboutAnEpisodeThatHasMovedOnIsDropped() async {
        var solo = 0
        let both = Both(), model = home(pair(both), solo: { _ in solo += 1 }), asked = model.items[0]
        model.replace([UpNextItem(track: advance(asked.track))], films: [])
        await model.answer(asked, both: true)
        await model.answer(asked, both: false)
        XCTAssertEqual(both.watched.count + solo, 0)
    }

    func testASecondTapKeepsWhoWasThere() async {
        var solo = 0
        let both = Both(), model = home(pair(both), solo: { _ in solo += 1 })
        async let first: Void = model.mark(model.items[0], together: true)
        async let second: Void = model.mark(model.items[0], together: true)
        _ = await (first, second)
        XCTAssertEqual(solo, 0, "both taps were for the two of you")
        XCTAssertEqual(Set(both.watched.map(\.episodeNumber)).count, both.watched.count)
    }

    func testWhatFitsYouBothIsOnlyWhatYoureInStepOn() {
        let items = [1, 2].map { UpNextItem(track: item("\($0)").track, nextRuntime: 40) }
        let film = FavoriteMovieDoc(movieId: "7", movieTitle: "Heat", moviePost: nil, moviePosterImage: nil, movieImage: nil, runtime: 90)
        let all = TonightPicker.candidates(feed: HomeFeed(upNext: items, films: [film]), today: today, calendar: cal)
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(TonightPicker.together(all, pair(Both())).map(\.id), ["tv-1"])
        XCTAssertEqual(TonightPicker.together(all, pair(Both(), theirs: 7)).map(\.id), [])
    }

    func testNewsComesOneShowAtATime() {
        let news = [("a", "1"), ("b", "2"), ("c", "1")].map { PairNews(id: $0.0, tvId: $0.1, title: "Show \($0.1)", season: 1, episode: 5) }
        XCTAssertEqual(Pair(status: .on, news: news).firstNews.map(\.id), ["a", "c"])
        XCTAssertEqual(Pair(status: .on).firstNews, [])
    }
}
