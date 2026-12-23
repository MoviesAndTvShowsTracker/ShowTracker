import XCTest
@testable import Marquee

final class StatsStoryTests: XCTestCase {
    private func entry(_ id: String, _ kind: LibraryEntry.Kind = .movie, rating: Int? = nil, lists: Set<LibraryList> = [.watched], watched: Int? = nil, aired: Int? = nil) -> LibraryEntry {
        LibraryEntry(kind: kind, id: id, title: "T\(id)", posterPath: "/\(id).jpg", year: nil, rating: rating, lists: lists, activityAt: nil, watched: watched, aired: aired)
    }

    // MARK: - This year against last

    private func race(_ today: String, _ logged: [String: Int]) -> YearRace? {
        YearRace(HouseNightsTests.house(today: today, logged: logged))
    }

    func testAheadAndBehind() {
        let race = race("2026-07-01", ["2025-02-01": 600, "2025-12-01": 900, "2026-01-10": 120, "2026-06-01": 1080])!
        XCTAssertEqual(race.today, 181)
        XCTAssertEqual(race.mine.last, 20)
        XCTAssertEqual(race.last.last, 25)
        XCTAssertEqual(race.words(race.today).title, "10 hours ahead of last year")
        XCTAssertEqual(race.words(race.today).line, "Today: 20 hours, against 10 by then last year.")
        XCTAssertEqual(race.words(40).title, "8 hours behind last year")
        XCTAssertTrue(race.words(40).line.hasSuffix(": 2 hours, against 10 by then last year."))
        XCTAssertEqual(race.words(0).title, "Neck and neck with last year")
    }

    func testTheRaceLeavesOutImports() {
        let race = race("2026-07-01", ["2025-02-01": 600, "2025-03-01": 9000, "2026-01-10": 660])!
        XCTAssertEqual(race.words(race.today).title, "1 hour ahead of last year")
        XCTAssertTrue(race.words(race.today).line.hasSuffix("Days logged all at once are left out."))
    }

    func testNoRaceWithoutALastYearOrInTheFirstWeek() {
        XCTAssertNil(race("2026-07-01", ["2026-01-10": 660]))
        XCTAssertNil(race("2026-01-05", ["2025-01-10": 660, "2026-01-02": 60]))
    }

    func testALeapYearFinishesTheRace() {
        let race = race("2028-12-31", ["2027-02-01": 600, "2028-02-01": 700])!
        XCTAssertEqual(race.today, 365)
        XCTAssertFalse(race.words(365).title.isEmpty)
        XCTAssertFalse(race.words(9999).title.isEmpty)
    }

    // MARK: - You against everyone

    func testKinderOrTougher() {
        let everyone = Dictionary(uniqueKeysWithValues: (1...6).map { ("movie\($0)", 7.0) })
        func room(_ rating: Int) -> TheRoom? { TheRoom((1...6).map { entry("\($0)", rating: rating) }, everyone: everyone) }
        XCTAssertEqual(room(9)?.title, "You're kinder than the room")
        XCTAssertEqual(room(5)?.title, "You're tougher than the room")
        XCTAssertEqual(room(7)?.title, "You agree with the room")
    }

    func testPilesByHowFarApart() {
        let everyone = ["movie1": 7.0, "movie2": 7.0, "movie3": 9.0, "movie4": 7.0, "tv1": 5.0]
        let room = TheRoom([entry("1", rating: 7), entry("2", rating: 7), entry("3", rating: 1), entry("4", rating: 9), entry("1", .tv, rating: 10), entry("5", rating: 4)], everyone: everyone)!
        XCTAssertEqual(room.seats.count, 5)
        let byKey = Dictionary(uniqueKeysWithValues: room.seats.map { ($0.entry.key, $0) })
        XCTAssertEqual(byKey["movie1"]?.column, 0)
        XCTAssertEqual([byKey["movie1"]!.row, byKey["movie2"]!.row].sorted(), [0, 1])
        XCTAssertEqual(byKey["movie3"]?.column, -7)
        XCTAssertEqual(byKey["movie4"]?.column, 5)
        XCTAssertEqual(byKey["tv1"]?.column, 7)
        XCTAssertEqual(room.seats[room.boldest].entry.key, "movie3")
        XCTAssertEqual(room.line, "Everything you've rated, against everyone else.")
    }

    func testTheRoomHoldsNinetyAndNeedsFive() {
        let entries = (1...200).map { entry("\($0)", rating: 8) }
        let room = TheRoom(entries, everyone: Dictionary(uniqueKeysWithValues: entries.map { ($0.key, 8.0) }))!
        XCTAssertEqual(room.seats.count, 90)
        XCTAssertEqual(room.line, "The last 90 you rated, against everyone else.")
        XCTAssertNil(TheRoom(Array(entries.prefix(4)), everyone: ["movie1": 8, "movie2": 8, "movie3": 8, "movie4": 8]))
    }

    // MARK: - Taste

    private func year(_ year: Int, _ by: [String: Int], mins: Int? = nil) -> StatsGenreYear { StatsGenreYear(year: year, mins: mins ?? by.values.reduce(0, +), by: by) }

    func testWhereAGenrePeaked() {
        let taste = TasteYears([year(2024, ["Crime": 60, "Drama": 40]), year(2025, ["Crime": 20, "Drama": 80]), year(2026, ["Crime": 10, "Drama": 85], mins: 100)])!
        XCTAssertEqual(taste.genres, ["Drama", "Crime"])
        XCTAssertEqual(taste.title("Crime"), "Your crime years peaked in 2024")
        XCTAssertEqual(taste.title("Drama"), "Drama has never been bigger: 85% this year")
        XCTAssertEqual(taste.first, "Drama")
    }

    func testBandsStackWithoutGaps() {
        let taste = TasteYears([year(2023, ["Drama": 5]), year(2024, ["Crime": 60, "Drama": 40]), year(2025, [:]), year(2026, ["Drama": 100])])!
        let bands = taste.bands(height: 100)
        XCTAssertEqual(bands.count, 2)
        for x in 0..<4 {
            XCTAssertEqual(bands[0][x].bottom, bands[1][x].top, accuracy: 0.001)
            XCTAssertGreaterThanOrEqual(bands[0][x].top, 0)
            XCTAssertLessThanOrEqual(bands[1][x].bottom, 100)
        }
        XCTAssertEqual(bands[0][2].top, bands[1][2].bottom, accuracy: 0.001)
    }

    func testTasteNeedsThreeYears() {
        XCTAssertNil(TasteYears([year(2025, ["Drama": 10]), year(2026, ["Drama": 10])]))
        XCTAssertNil(TasteYears([year(2024, [:]), year(2025, ["Drama": 10]), year(2026, ["Drama": 10])]))
        XCTAssertNil(TasteYears([]))
        XCTAssertEqual(TasteYears((1990...2026).map { year($0, ["Drama": 10]) })?.years.count, 16)
    }

    // MARK: - Walking out

    func testWhereYouWalkOut() {
        let stopped: Set<LibraryList> = [.paused]
        let out = WalkOuts([
            entry("1", .tv, lists: stopped, watched: 4, aired: 8), entry("2", .tv, lists: stopped, watched: 1, aired: 9), entry("3", .tv, lists: stopped, watched: 3, aired: 20),
            entry("4", .tv, lists: stopped, watched: 0, aired: 10), entry("5", .tv, lists: stopped, watched: 6, aired: 6), entry("6", .tv, lists: [.watching], watched: 2, aired: 6),
        ])!
        XCTAssertEqual(out.shows.map(\.id), ["1", "2", "3"])
        XCTAssertEqual(out.title, "You usually leave after three episodes")
        XCTAssertNil(WalkOuts([entry("1", .tv, lists: stopped, watched: 4, aired: 8)]))
        XCTAssertEqual(WalkOuts((1...3).map { entry("\($0)", .tv, lists: stopped, watched: 1, aired: 9) })?.title, "You usually leave after one episode")
        XCTAssertEqual(WalkOuts((1...3).map { entry("\($0)", .tv, lists: stopped, watched: 24, aired: 90) })?.title, "You usually leave after 24 episodes")
    }

    func testLongShowsShareSeats() {
        XCTAssertEqual(WalkOuts.seats(seen: 4, of: 8).lit, 4)
        XCTAssertEqual(WalkOuts.seats(seen: 4, of: 8).all, 8)
        XCTAssertEqual(WalkOuts.seats(seen: 100, of: 200).lit, 12)
        XCTAssertEqual(WalkOuts.seats(seen: 100, of: 200).all, 24)
        XCTAssertEqual(WalkOuts.seats(seen: 1, of: 500).lit, 1)
        XCTAssertEqual(WalkOuts.seats(seen: 499, of: 500).lit, 23)
    }

    // MARK: - Back to back

    func testEverythingBackToBack() {
        let now = HouseNightsTests.date("2026-06-01")
        let long = BackToBack(minutes: 167 * 1440 + 30, now: now)!
        XCTAssertEqual(long.big, "167 days")
        XCTAssertTrue(long.line.contains("Press play now and you'd stand up on"))
        XCTAssertFalse(long.line.contains("2026"))
        XCTAssertTrue(BackToBack(minutes: 300 * 1440, now: now)!.line.contains("2027"))
        XCTAssertEqual(BackToBack(minutes: 31 * 60, now: now)!.big, "31 hours")
        XCTAssertNil(BackToBack(minutes: 0, now: now))
    }

    // MARK: - Watchlist

    func testWhenTheWatchlistEnds() {
        let now = HouseNightsTests.date("2026-06-01")
        let end = WatchlistEnd(films: 24, perWeek: 2, now: now)
        XCTAssertEqual(end.line, "24 films, two a week.")
        XCTAssertEqual(Calendar.house.dateComponents([.day], from: now, to: end.end).day, 84)
        XCTAssertTrue(end.title.hasPrefix("Your watchlist ends on "))
        XCTAssertFalse(end.title.contains("2026"))
        XCTAssertTrue(WatchlistEnd(films: 800, perWeek: 1, now: now).title.contains("2041"))
        XCTAssertEqual(WatchlistEnd(films: 1, perWeek: 7, now: now).line, "1 film, seven a week.")
    }

    func testOnlyFilmsStillToSeeCount() {
        XCTAssertEqual(WatchlistEnd.films(in: [entry("1", lists: [.watchlist]), entry("2", lists: [.watchlist, .watched]), entry("3", .tv, lists: [.watchlist]), entry("4")]).map(\.id), ["1"])
    }

    func testTonightInOtherYearsIsOnlyForToday() {
        let then = [StatsOtherYear(date: "2025-06-01", kind: "tv", id: "1", title: "Chernobyl", poster: nil, episodes: 3, mins: 180),
                    StatsOtherYear(date: "2020-06-01", kind: "movie", id: "2", title: "Coco", poster: nil, episodes: 0, mins: 105)]
        let now = HouseNightsTests.date("2026-06-01")
        XCTAssertEqual(OtherYears.items(then, now: now).map(OtherYears.line(now: now)), ["1 year ago. 3 episodes in a row.", "6 years ago. 1 h 45 min."])
        XCTAssertTrue(OtherYears.items(then, now: HouseNightsTests.date("2026-06-02")).isEmpty)
        let one = StatsOtherYear(date: "2025-06-01", kind: "tv", id: "1", title: "Chernobyl", poster: nil, episodes: 1, mins: 60)
        XCTAssertEqual(OtherYears.line(now: now)(one), "1 year ago. 1 episode.")
    }
}
