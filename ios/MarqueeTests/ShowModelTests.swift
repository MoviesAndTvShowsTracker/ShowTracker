import XCTest
@testable import Marquee

@MainActor
final class ShowModelTests: XCTestCase {
    private final class Sent { var marked: [[String]] = []; var unmarked: [[String]] = [] }

    private func ep(_ s: Int, _ e: Int, aired: Bool = true) -> TVEpisode {
        TVEpisode(id: s * 1000 + e, name: "S\(s)E\(e)", overview: nil, still_path: nil, episode_number: e,
                  season_number: s, runtime: 40, air_date: aired ? "2020-01-01" : "2099-01-01")
    }

    private func model(
        _ seasons: [Int: [TVEpisode]], watched: Set<String> = [], next: (Int, Int)? = nil, status: String? = "watching",
        sent: Sent, fails: Bool = false, pair: PairStore = PairStore(pair: Pair())
    ) -> ShowModel {
        let server = ShowServer(
            season: { _, number in seasons[number] },
            mark: { body, _ in
                if fails { throw URLError(.notConnectedToInternet) }
                sent.marked.append(body.episodes.map { "\($0.seasonNumber)-\($0.episodeNumber)" })
                return ShowChange()
            },
            unmark: { body, _ in
                sent.unmarked.append(body.episodes.map { "\($0.seasonNumber)-\($0.episodeNumber)" })
                return ShowChange()
            }
        )
        let model = ShowModel(tvId: 1, server: server, pair: pair)
        model.log.watched = watched
        model.log.tracking = status.map { TrackingRecord(tvId: "1", status: $0, nextSeason: next?.0, nextEpisode: next?.1) }
        model.seasons = seasons.map { SeasonInfo(number: $0.key, episodeCount: $0.value.count) }.sorted { $0.number < $1.number }
        return model
    }

    func testTappingAheadLogsUpToThereAndUndoTakesBackExactlyThose() async {
        let sent = Sent()
        let show = model([1: (1...10).map { ep(1, $0) }], watched: ["1-1", "1-2", "1-3"], next: (1, 4), sent: sent)
        show.log.ratings = ["1-1": 8, "1-2": 6, "1-3": 10]
        await show.tap(ep(1, 8))
        let wanted = ["1-4", "1-5", "1-6", "1-7", "1-8"]
        XCTAssertEqual(sent.marked, [wanted])
        XCTAssertEqual(show.toast?.title, "5 episodes logged")
        await show.undoLast()
        XCTAssertEqual(sent.unmarked, [wanted])
        XCTAssertEqual(show.log.watched, ["1-1", "1-2", "1-3"])
        XCTAssertEqual(show.log.ratings, ["1-1": 8, "1-2": 6, "1-3": 10])
    }

    func testNextFollowsTheRealSeasons() async {
        // Season 2 carries on from 3, and there's no season 3.
        let show = model([1: [ep(1, 1), ep(1, 2)], 2: [ep(2, 3), ep(2, 4)], 4: [ep(4, 1)]], watched: ["1-1", "1-2"], next: (1, 2), sent: Sent())
        for season in [1, 2] { show.season = season; await show.loadSeason() }
        XCTAssertEqual(show.next, EpisodePointer(season: 2, episode: 3))
        show.log.watched.formUnion(["2-3", "2-4"])
        XCTAssertEqual(show.next, EpisodePointer(season: 4, episode: 1))
        show.log.watched.insert("4-1")
        XCTAssertNil(show.next)
    }

    func testNextKnowsASeasonIsOverBeforeItHasLoaded() {
        let show = model([1: [ep(1, 1), ep(1, 2)], 2: [ep(2, 1)]], watched: ["1-1", "1-2"], next: (1, 2), sent: Sent())
        XCTAssertEqual(show.next, EpisodePointer(season: 2, episode: 1))
    }

    func testTappingTheNextOneLogsJustThatOne() async {
        let sent = Sent()
        // 1-2 was skipped on purpose; the server says 1-4 is next.
        let show = model([1: (1...10).map { ep(1, $0) }], watched: ["1-1", "1-3"], next: (1, 4), sent: sent)
        await show.tap(ep(1, 4))
        XCTAssertEqual(sent.marked, [["1-4"]])
    }

    func testAheadReachesBackIntoEarlierSeasons() async {
        let sent = Sent()
        let show = model([1: [ep(1, 1), ep(1, 2)], 2: [ep(2, 1), ep(2, 2)]], watched: ["1-1"], next: (1, 2), sent: sent)
        await show.tap(ep(2, 1))
        XCTAssertEqual(sent.marked, [["1-2", "2-1"]])
    }

    func testAnEarlierSeasonThatWontLoadLogsNothing() async {
        let sent = Sent()
        let show = model([2: [ep(2, 1)]], next: (1, 1), sent: sent)
        show.seasons = [SeasonInfo(number: 1, episodeCount: 5), SeasonInfo(number: 2, episodeCount: 1)]
        await show.tap(ep(2, 1))
        XCTAssertEqual(sent.marked, [])
        XCTAssertEqual(show.log.watched, [])
    }

    func testAFailedSavePutsItBack() async {
        let show = model([1: [ep(1, 1), ep(1, 2)]], next: (1, 1), sent: Sent(), fails: true)
        await show.tap(ep(1, 1))
        XCTAssertEqual(show.log.watched, [])
        XCTAssertNil(show.toast)
    }

    func testWatchedOpensItsLogAndUnairedDoesNothing() async {
        let sent = Sent()
        let show = model([1: [ep(1, 1), ep(1, 2, aired: false)]], watched: ["1-1"], next: (1, 2), sent: sent)
        await show.tap(ep(1, 1))
        XCTAssertEqual(show.sheet, .edit(ep(1, 1)))
        await show.tap(ep(1, 2, aired: false))
        XCTAssertEqual(sent.marked, [])
    }

    func testInARewatchTappingAWatchedOneTakesItBack() async {
        let sent = Sent()
        let show = model([1: [ep(1, 1), ep(1, 2)]], watched: ["1-1"], next: (1, 2), status: "rewatching", sent: sent)
        await show.tap(ep(1, 1))
        XCTAssertEqual(sent.unmarked, [["1-1"]])
        XCTAssertNil(show.sheet)
    }

    func testASpecialLogsOnlyItself() async {
        let sent = Sent()
        let show = model([0: [ep(0, 1), ep(0, 2)], 1: [ep(1, 1)]], next: (1, 1), sent: sent)
        await show.tap(ep(0, 2))
        XCTAssertEqual(sent.marked, [["0-2"]])
        XCTAssertEqual(show.watchedCount, 0, "specials never count")
    }

    func testFinishingASeasonRipplesOncePerSeason() async {
        let show = model([1: [ep(1, 1), ep(1, 2)], 2: [ep(2, 1)]], watched: ["1-1"], next: (1, 2), sent: Sent())
        await show.tap(ep(1, 2))
        XCTAssertEqual(show.finished, 1)
        XCTAssertEqual(show.toast?.title, "Season 1 finished")
        await show.undoLast()
        show.finished = nil
        await show.tap(ep(1, 2))
        XCTAssertNil(show.finished, "already celebrated")
    }

    func testQuickTapsAreAllKept() async {
        let sent = Sent()
        let show = model([1: (1...5).map { ep(1, $0) }], next: (1, 1), sent: sent)
        let (first, second) = (ep(1, 1), ep(1, 2))
        let a = Task { await show.tap(first) }
        let b = Task { await show.tap(second) }
        await a.value
        await b.value
        XCTAssertEqual(show.log.watched, ["1-1", "1-2"])
        XCTAssertEqual(Set(sent.marked.flatMap { $0 }), ["1-1", "1-2"])
        XCTAssertEqual(sent.marked.flatMap { $0 }.count, 2)
    }

    // MARK: - With someone

    private final class Both { var watched: [MarkEpisodeBody] = []; var undone: [MarkEpisodeBody] = [] }

    /// Two people in step on 1-4, or with Sam somewhere else.
    private func together(sent: Sent, both: Both, theirs: Int = 4, fails: Bool = false, keepsTheirs: Bool = false) -> ShowModel {
        let place = PairPlace(next: EpisodePointer(season: 1, episode: theirs), seen: (1..<theirs).map { "1-\($0)" })
        let pair = Pair(status: .on, name: "Sam", shows: [PairShow(tvId: "1", title: "Show", poster: nil, sharing: .both, mine: place, theirs: place)])
        let store = PairStore(pair: pair, server: PairServer(
            load: { throw APIError.empty }, send: { _, _ in pair }, preview: { _ in throw APIError.empty },
            watched: { body in
                if fails { throw APIError.server(message: "Sam is on S1 E9.", status: 409) }
                both.watched.append(body)
                return nil
            },
            unwatched: { body in both.undone.append(body); return (!keepsTheirs, nil) }
        ))
        let show = model([1: (1...8).map { ep(1, $0) }], watched: ["1-1", "1-2", "1-3"], next: (1, 4), sent: sent, pair: store)
        return show
    }

    func testWatchingTogetherLogsOnceForBothAndUndoTakesBothBack() async {
        let sent = Sent(), both = Both(), show = together(sent: sent, both: both)
        XCTAssertEqual(show.shared?.standing, .step(EpisodePointer(season: 1, episode: 4)))
        await show.markTogether(ep(1, 4))
        XCTAssertEqual(both.watched.map(\.episodeNumber), [4])
        XCTAssertEqual(sent.marked, [], "the server writes mine too")
        XCTAssertEqual(show.toast?.title, "Logged for you both")
        XCTAssertTrue(show.log.watched.contains("1-4"))
        XCTAssertEqual(show.shared?.standing, .step(EpisodePointer(season: 1, episode: 5)))
        await show.undoLast()
        XCTAssertEqual(both.undone.map(\.clientId), both.watched.map(\.clientId))
        XCTAssertEqual(sent.unmarked, [])
        XCTAssertEqual(show.shared?.standing, .step(EpisodePointer(season: 1, episode: 4)))
    }

    func testUndoSaysWhenTheirsStays() async {
        let show = together(sent: Sent(), both: Both(), keepsTheirs: true)
        await show.markTogether(ep(1, 4))
        await show.undoLast()
        XCTAssertEqual(show.toast?.title, "Taken out of yours. Sam's stays.")
        XCTAssertFalse(show.log.watched.contains("1-4"))
    }

    func testANoFromTheServerPutsItBack() async {
        let show = together(sent: Sent(), both: Both(), fails: true)
        await show.markTogether(ep(1, 4))
        XCTAssertFalse(show.log.watched.contains("1-4"))
        XCTAssertNil(show.toast)
        XCTAssertEqual(show.shared?.standing, .step(EpisodePointer(season: 1, episode: 4)))
    }

    func testTappingTheOneYoureBothOnAsksWhoWatched() async {
        let sent = Sent(), show = together(sent: sent, both: Both())
        await show.tap(ep(1, 4))
        XCTAssertEqual(show.sheet, .who(ep(1, 4)))
        XCTAssertEqual(sent.marked, [])
        await show.logOnly(ep(1, 4))
        XCTAssertEqual(sent.marked, [["1-4"]])
        XCTAssertEqual(show.shared?.standing, .behind(1))
    }

    func testTappingAnyOtherOneIsJustYours() async {
        let sent = Sent(), show = together(sent: sent, both: Both(), theirs: 7)
        XCTAssertEqual(show.shared?.standing, .ahead(3))
        await show.tap(ep(1, 5))
        XCTAssertNil(show.sheet)
        XCTAssertEqual(sent.marked, [["1-4", "1-5"]])
        let skipping = together(sent: sent, both: Both())
        await skipping.tap(ep(1, 6))
        XCTAssertEqual(sent.marked.last, ["1-4", "1-5", "1-6"], "several at once are only yours")
    }

    func testPressingTwiceLogsOnce() async {
        let both = Both(), show = together(sent: Sent(), both: both), next = ep(1, 4)
        async let one: Void = show.markTogether(next)
        async let two: Void = show.markTogether(next)
        _ = await (one, two)
        XCTAssertEqual(both.watched.count, 1)
    }

    func testARewatchIsYourOwn() async {
        let show = together(sent: Sent(), both: Both())
        show.log.tracking = TrackingRecord(tvId: "1", status: "rewatching", nextSeason: 1, nextEpisode: 4)
        XCTAssertNil(show.shared)
    }

    /// The second goes only once the first has landed, or the server says Sam isn't there yet.
    func testTwoEpisodesInARowGoOneAfterTheOther() async {
        var sending = 0, most = 0, sent: [Int] = []
        let place = PairPlace(next: EpisodePointer(season: 1, episode: 4), seen: ["1-1", "1-2", "1-3"])
        let pair = Pair(status: .on, name: "Sam", shows: [PairShow(tvId: "1", title: "Show", poster: nil, sharing: .both, mine: place, theirs: place)])
        let store = PairStore(pair: pair, server: PairServer(
            load: { throw APIError.empty }, send: { _, _ in pair }, preview: { _ in throw APIError.empty },
            watched: { body in
                sending += 1
                most = max(most, sending)
                try await Task.sleep(for: .milliseconds(30))
                sending -= 1
                sent.append(body.episodeNumber)
                return nil
            },
            unwatched: { _ in (true, nil) }
        ))
        let show = model([1: (1...8).map { ep(1, $0) }], watched: ["1-1", "1-2", "1-3"], next: (1, 4), sent: Sent(), pair: store)
        let four = ep(1, 4), five = ep(1, 5)
        let one = Task { await show.markTogether(four) }
        try? await Task.sleep(for: .milliseconds(10))
        XCTAssertEqual(show.shared?.standing, .step(EpisodePointer(season: 1, episode: 5)), "theirs moves on at once")
        let two = Task { await show.markTogether(five) }
        await one.value
        await two.value
        XCTAssertEqual(most, 1)
        XCTAssertEqual(sent, [4, 5])
    }

    func testTheHintOnlyPromisesWhatsTrue() {
        let show = together(sent: Sent(), both: Both())
        show.seasons = [SeasonInfo(number: 1, episodeCount: 8), SeasonInfo(number: 2, episodeCount: 6)]
        func at(_ s: Int, _ e: Int) -> EpisodePointer { EpisodePointer(season: s, episode: e) }
        XCTAssertEqual(show.gap(from: at(1, 4), to: at(1, 6)), 2)
        XCTAssertEqual(show.gap(from: at(1, 7), to: at(2, 2)), 3)
        XCTAssertNil(show.gap(from: at(1, 4), to: nil))
    }
}
