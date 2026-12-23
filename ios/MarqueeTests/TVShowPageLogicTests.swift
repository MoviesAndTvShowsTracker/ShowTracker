import XCTest
@testable import Marquee

final class TVShowPageLogicTests: XCTestCase {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    var today: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 25))! }

    private func state(
        _ status: String?,
        rating: Double = 0,
        first: String? = "2024-01-01",
        showStatus: String? = "Returning Series",
        seasons: [Int] = [1, 2]
    ) -> TVHeaderState {
        TVShowPageLogic.headerState(
            status: status, showRating: rating, seasons: seasons,
            firstAirDate: first, showStatus: showStatus, today: today, calendar: cal
        )
    }

    func testNotStartedTargetsFirstSeason() {
        XCTAssertEqual(state(nil), .notStarted(season: 1))
    }

    func testDroppedReadsAsPaused() {
        XCTAssertEqual(state("dropped"), .paused)
    }

    func testTrackedStatesMap() {
        XCTAssertEqual(state("watching"), .watching)
        XCTAssertEqual(state("rewatching"), .rewatching)
        XCTAssertEqual(state("paused"), .paused)
        XCTAssertEqual(state("completed"), .finished(rated: false))
        XCTAssertEqual(state("completed", rating: 4), .finished(rated: true))
    }

    func testPremiereStateForFutureShow() {
        XCTAssertEqual(state(nil, first: "2026-12-03"), .premieres(label: "Premieres Dec 3"))
    }

    func testPremiereTodayCountsAsAired() {
        XCTAssertEqual(state(nil, first: "2026-11-25"), .notStarted(season: 1))
    }

    func testPlannedWithoutDate() {
        XCTAssertEqual(state(nil, first: nil, showStatus: "Planned"), .premieres(label: "Not aired yet"))
    }

    func testStartSkipsSpecials() {
        XCTAssertEqual(TVShowPageLogic.startSeason([0, 1, 2]), 1)
        XCTAssertEqual(state(nil, seasons: [0, 2, 3]), .notStarted(season: 2))
    }

    func testStartFallsBackToOne() {
        XCTAssertEqual(TVShowPageLogic.startSeason([]), 1)
    }

    // MARK: The "…" menu

    private func actions(_ state: TVHeaderState, seasons: Int = 3, done: Bool = false, fav: Bool = false, list: Bool = false) -> [ShowAction] {
        TVShowPageLogic.actions(state: state, season: 2, seasonCount: seasons, seasonDone: done, isFavourite: fav, onWatchlist: list)
    }

    func testActionsPerState() {
        XCTAssertEqual(actions(.notStarted(season: 1)), [.markSeason(2), .markShow, .favourite(true), .watchlist(true), .share])
        XCTAssertEqual(actions(.premieres(label: "")), [.favourite(true), .watchlist(true), .share])
        XCTAssertEqual(actions(.watching), [.markSeason(2), .markShow, .pause, .favourite(true), .share])
        XCTAssertEqual(actions(.rewatching), [.markSeason(2), .cancelRewatch, .favourite(true), .share])
        XCTAssertEqual(actions(.paused), [.resume, .markSeason(2), .markShow, .favourite(true), .share])
        XCTAssertEqual(actions(.finished(rated: true), done: true), [.startRewatch, .unmarkSeason(2), .favourite(true), .watchlist(true), .share])
    }

    func testOneSeasonNeverOffersTheWholeShow() {
        XCTAssertFalse(actions(.watching, seasons: 1).contains(.markShow))
    }

    func testActionsReadTheOtherWayOnceDone() {
        let all = actions(.watching, done: true, fav: true, list: true)
        XCTAssertTrue(all.contains(.unmarkSeason(2)) && !all.contains(.markSeason(2)))
        XCTAssertTrue(all.contains(.favourite(false)))
        XCTAssertTrue(all.contains(.watchlist(false)), "still on the list, so it can come off")
    }

    // MARK: The line under the title

    func testProgressLine() {
        func line(_ state: TVHeaderState, _ watched: Int, times: Int = 1, dropped: Bool = false) -> String {
            TVShowPageLogic.progressLine(state: state, watched: watched, total: 62, rewatch: 2, timesCompleted: times, dropped: dropped, facts: "5 seasons, since 2008")
        }
        XCTAssertEqual(line(.notStarted(season: 1), 0), "5 seasons, since 2008")
        XCTAssertEqual(line(.premieres(label: "Premieres Dec 3"), 0), "Premieres Dec 3")
        XCTAssertEqual(line(.watching, 12), "12 of 62 episodes watched")
        XCTAssertEqual(line(.paused, 12), "Paused, 12 of 62 episodes watched")
        XCTAssertEqual(line(.paused, 12, dropped: true), "Stopped, 12 of 62 episodes watched")
        XCTAssertEqual(line(.rewatching, 3), "Rewatch 2, 3 of 62 episodes")
        XCTAssertEqual(line(.finished(rated: true), 62), "All 62 episodes watched")
        XCTAssertEqual(line(.finished(rated: true), 62, times: 3), "All 62 episodes watched, 3 times")
    }

    func testFactsLine() {
        XCTAssertEqual(TVShowPageLogic.factsLine(seasons: 23, first: "2005-03-27", last: "2026-01-01", ended: false), "23 seasons, since 2005")
        XCTAssertEqual(TVShowPageLogic.factsLine(seasons: 5, first: "2008-01-20", last: "2013-09-29", ended: true), "5 seasons, 2008 to 2013")
        XCTAssertEqual(TVShowPageLogic.factsLine(seasons: 1, first: "2019-05-06", last: "2019-06-03", ended: true), "1 season, 2019")
        XCTAssertEqual(TVShowPageLogic.factsLine(seasons: nil, first: nil, last: nil, ended: false), "")
    }
}
