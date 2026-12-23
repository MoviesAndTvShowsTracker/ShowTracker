import XCTest
@testable import Marquee

final class FilmPlayTests: XCTestCase {
    func testServerDatesParseWithAndWithoutMilliseconds() {
        XCTAssertNotNil(ISODate.parse("2024-02-14T20:00:00.000Z"))
        XCTAssertNotNil(ISODate.parse("2024-02-14T20:00:00Z"))
        XCTAssertNil(ISODate.parse("yesterday"))
        XCTAssertNil(ISODate.parse(nil))
        XCTAssertEqual(ISODate.string(ISODate.parse("2024-02-14T20:00:00.000Z")!), "2024-02-14T20:00:00.000Z")
    }

    func testPlaysDecodeWithStarsOutOfFive() throws {
        let json = #"[{"id":"a","watchedAt":"2024-02-14T20:00:00.000Z","note":"With Mom","rating":9,"isRewatch":false},{"id":"b","watchedAt":null,"note":"","rating":null,"isRewatch":true}]"#
        let plays = try JSONDecoder().decode([FilmPlay].self, from: Data(json.utf8))
        XCTAssertEqual(plays[0].stars, 4.5)
        let low = try JSONDecoder().decode(FilmPlay.self, from: Data(#"{"id":"c","rating":4}"#.utf8))
        XCTAssertEqual(low.stars, 2, "stored ratings are 1–10: 4 is two stars")
        XCTAssertEqual(plays[0].noteText, "With Mom")
        XCTAssertNotNil(plays[0].date)
        XCTAssertEqual(plays[1].stars, 0)
        XCTAssertNil(plays[1].noteText, "empty notes read as none")
        XCTAssertTrue(plays[1].isRewatch == true)
    }

    func testSeenTitle() {
        XCTAssertNil(FilmPageLogic.seenTitle(0))
        XCTAssertEqual(FilmPageLogic.seenTitle(1), "You've seen it once")
        XCTAssertEqual(FilmPageLogic.seenTitle(2), "You've seen it twice")
        XCTAssertEqual(FilmPageLogic.seenTitle(3), "You've seen it three times")
        XCTAssertEqual(FilmPageLogic.seenTitle(9), "You've seen it nine times")
        XCTAssertEqual(FilmPageLogic.seenTitle(12), "You've seen it 12 times")
    }

    func testAnUnreleasedFilmCantBeWatchedYet() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 9))!
        XCTAssertTrue(FilmPageLogic.isUnreleased("2026-12-23", today: today, calendar: cal))
        XCTAssertFalse(FilmPageLogic.isUnreleased("2026-12-22", today: today, calendar: cal))
        XCTAssertFalse(FilmPageLogic.isUnreleased(nil, today: today, calendar: cal), "no date: don't block logging it")
        XCTAssertFalse(FilmPageLogic.isUnreleased("", today: today, calendar: cal))
    }
}
