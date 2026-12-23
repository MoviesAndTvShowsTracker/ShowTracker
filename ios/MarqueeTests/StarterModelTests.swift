import XCTest
@testable import Marquee

@MainActor
final class StarterModelTests: XCTestCase {
    private final class Log: @unchecked Sendable {
        var started: [String] = []
        var marked: [BatchEpisodesBody] = []
        var broken: Set<String> = []
    }

    private let log = Log()

    override func setUp() async throws {
        ResponseCache.use(userId: "starter-tests")
        ResponseCache.clearAll()
    }

    private func model() -> StarterModel {
        let log = log
        return StarterModel(server: StarterServer(
            detail: { id in Self.detail(id) },
            season: { _, season in (1...10).map { Self.episode(season, $0) } },
            start: { body in
                if log.broken.contains(body.tvId) { throw URLError(.timedOut) }
                log.started.append(body.tvId)
            },
            mark: { body in
                if log.broken.contains(body.tvId) { throw URLError(.timedOut) }
                log.marked.append(body)
            }
        ))
    }

    nonisolated private static func detail(_ id: Int) -> TVDetail {
        let json = #"{"id":\#(id),"name":"Show \#(id)","number_of_episodes":40,"seasons":[{"season_number":0,"episode_count":3},{"season_number":1,"episode_count":10},{"season_number":2,"episode_count":10},{"season_number":3,"episode_count":10},{"season_number":4,"episode_count":10}]}"#
        return try! JSONDecoder().decode(TVDetail.self, from: Data(json.utf8))
    }

    nonisolated private static func episode(_ season: Int, _ number: Int) -> TVEpisode {
        TVEpisode(id: season * 100 + number, name: "E\(number)", overview: nil, still_path: nil, episode_number: number, season_number: season, runtime: 50, air_date: "2020-01-01")
    }

    private func show(_ id: Int) -> MediaItem {
        MediaItem(id: id, title: nil, name: "Show \(id)", overview: nil, poster_path: "/p\(id).jpg", backdrop_path: nil, release_date: nil, first_air_date: "2020-01-01", vote_average: nil, media_type: "tv", genre_ids: nil)
    }

    func testJustStartingOnlyStartsTracking() async {
        let model = model()
        model.toggle(show(1))
        let failed = await model.finish()
        XCTAssertEqual(failed, [])
        XCTAssertEqual(log.started, ["1"])
        XCTAssertTrue(log.marked.isEmpty)
    }

    func testEverythingUpToYourEpisodeIsMarkedWithoutADate() async throws {
        let model = model()
        model.toggle(show(1))
        model.positions[1] = EpisodePointer(season: 3, episode: 4)
        _ = await model.finish()
        let body = try XCTUnwrap(log.marked.first)
        XCTAssertEqual(body.undated, true)
        XCTAssertEqual(body.episodes.count, 24)
        XCTAssertEqual(body.episodes.last.map { [$0.seasonNumber, $0.episodeNumber] }, [3, 4])
        XCTAssertFalse(body.episodes.contains { $0.seasonNumber == 0 })
        XCTAssertTrue(log.started.isEmpty)
    }

    func testTheStartOfASeasonMeansTheOnesBeforeIt() async throws {
        let model = model()
        model.toggle(show(1))
        model.positions[1] = StarterModel.start(of: 3, in: [1, 2, 3, 4])
        _ = await model.finish()
        XCTAssertEqual(try XCTUnwrap(log.marked.first).episodes.count, 20)
        XCTAssertNil(StarterModel.start(of: 1, in: [1, 2, 3]))
    }

    func testOneFailureDoesntStopTheOthersAndCanBeTriedAgain() async {
        let model = model()
        for id in 1...3 { model.toggle(show(id)) }
        log.broken = ["2"]
        let failed = await model.finish()
        XCTAssertEqual(failed, [2])
        XCTAssertEqual(Set(log.started), ["1", "3"])
        log.broken = []
        let again = await model.finish()
        XCTAssertEqual(again, [])
        XCTAssertEqual(log.started.sorted(), ["1", "2", "3"], "the saved ones aren't sent twice")
    }

    func testComingBackHalfWayKeepsYourPlace() {
        let first = model()
        first.toggle(show(1))
        first.toggle(show(2))
        first.next()
        first.positions[1] = EpisodePointer(season: 2, episode: 5)
        first.next()
        let second = model()
        XCTAssertTrue(second.resume())
        XCTAssertEqual(second.picks.map(\.id), [1, 2])
        XCTAssertEqual(second.step, .position(1))
        XCTAssertEqual(second.positions[1], EpisodePointer(season: 2, episode: 5))
        XCTAssertTrue(second.isOpen)
    }

    func testOnlyAnEmptyDiaryIsAskedAndOnlyOnce() {
        let model = model()
        XCTAssertFalse(model.resume())
        var feed = HomeFeed.empty
        feed.pausedCount = 1
        model.offer(for: feed)
        XCTAssertFalse(model.isOpen)
        model.offer(for: .empty)
        XCTAssertTrue(model.isOpen)
        model.skip()
        model.offer(for: .empty)
        XCTAssertFalse(model.isOpen)
        let later = self.model()
        XCTAssertFalse(later.resume())
        later.offer(for: .empty)
        XCTAssertFalse(later.isOpen)
    }

    func testHomeShowsYourPicksAtOnce() async throws {
        let model = model()
        for id in 1...3 { model.toggle(show(id)) }
        for id in 1...3 { await model.load(id) }
        model.positions[2] = EpisodePointer(season: 1, episode: 10)
        model.positions[3] = EpisodePointer(season: 4, episode: 10)
        let feed = model.homeFeed()
        XCTAssertEqual(feed.upNext.map(\.track.tvId), ["1", "2"], "nothing left of the third")
        let progress = feed.upNext.map { ShowProgress.from(track: $0.track) }
        XCTAssertEqual(progress.map(\.next?.season), [1, 2])
        XCTAssertEqual(progress.map(\.next?.episode), [1, 1])
        XCTAssertEqual(progress.map(\.watched), [0, 10])
    }

    func testClosingTheAppMidSaveFinishesNextTime() async {
        let first = model()
        first.toggle(show(1))
        log.broken = ["1"]
        first.leaveForHome()
        _ = await first.saving?.value
        XCTAssertEqual(first.failed, [1])
        log.broken = []
        let second = model()
        XCTAssertFalse(second.resume())
        XCTAssertFalse(second.isOpen)
        _ = await second.saving?.value
        XCTAssertEqual(log.started, ["1"])
    }

    func testADiaryFilledSomewhereElseEndsIt() {
        let first = model()
        first.toggle(show(1))
        var feed = HomeFeed.empty
        feed.pausedCount = 3
        let open = model()
        XCTAssertTrue(open.resume())
        open.offer(for: feed)
        XCTAssertFalse(open.isOpen)
        XCTAssertFalse(model().resume(), "and it stays ended")
        first.open()
        first.toggle(show(2))
        HomeService.store(feed)
        XCTAssertFalse(model().resume(), "Home already has something")
        // Seen once is enough: Home's copy comes and goes.
        model().offer(for: feed)
        HomeService.clearCache()
        XCTAssertFalse(model().resume(), "setting up is over for good")
    }

    func testGoingBackAndTakingAPickOff() {
        let model = model()
        model.toggle(show(1))
        model.toggle(show(2))
        model.next()
        XCTAssertEqual(model.step, .position(0))
        model.back()
        XCTAssertEqual(model.step, .picks)
        model.toggle(show(1))
        XCTAssertEqual(model.picks.map(\.id), [2])
    }
}
