import XCTest
@testable import Marquee

final class MonthModelTests: XCTestCase {
    private func calendar(monday: Bool = false) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.locale = Locale(identifier: "en_US")
        c.firstWeekday = monday ? 2 : 1
        return c
    }

    private func ep(_ n: Int, _ at: String?, show: String = "1", rating: Double? = nil) -> DiaryActivityItem {
        DiaryActivityItem(id: "\(show)-\(n)-\(at ?? "")", kind: "episode", mediaId: show, title: "Show \(show)", posterPath: "/s\(show).jpg",
                          watchedAt: at, rating: rating, seasonNumber: 1, episodeNumber: n)
    }

    private func film(_ id: String, _ at: String) -> DiaryActivityItem {
        DiaryActivityItem(id: id, kind: "film", mediaId: id, title: "Film \(id)", posterPath: "/f\(id).jpg", watchedAt: at)
    }

    private func december(_ items: [DiaryActivityItem] = [], monday: Bool = false) -> MonthModel {
        let cal = calendar(monday: monday)
        let today = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 21))!
        return MonthModel(month: today, items: items, today: today, calendar: cal)
    }

    func testDecember2026StartsOnATuesday() {
        XCTAssertEqual(december(monday: true).leadingBlanks, 1)
        XCTAssertEqual(december().leadingBlanks, 2)
        XCTAssertEqual(december().days.map(\.number), Array(1...31))
    }

    func testDaysAheadAreInTheFuture() {
        let days = december().days
        XCTAssertEqual(days.filter { !$0.isFuture }.map(\.number), Array(1...22))
    }

    func testLateAtNightStaysOnThatDay() {
        // 11:30 pm on the 12th in New York.
        let month = december([film("a", "2026-12-13T04:30:00.000Z")])
        XCTAssertEqual(month.days[11].count, 1)
        XCTAssertEqual(month.days[12].count, 0)
        XCTAssertEqual(month.newestDay, 12)
    }

    func testEpisodesOfOneShowShareARow() {
        let month = december([
            film("a", "2026-12-12T23:00:00Z"),
            ep(3, "2026-12-12T22:00:00Z"), ep(2, "2026-12-12T21:00:00Z"), ep(1, "2026-12-12T20:00:00Z"),
            ep(7, "2026-12-12T19:00:00Z", show: "2"),
        ])
        let rows = month.rows(on: 12)
        XCTAssertEqual(rows.map(\.title), ["Film a", "Show 1", "Show 2"])
        XCTAssertEqual(rows.map(\.detail), ["Film", "3 episodes", "S1 E7"])
        XCTAssertEqual(rows[1].logs.count, 3)
        XCTAssertEqual(month.days[11].count, 5)
        XCTAssertEqual(month.days[11].posterPath, "/fa.jpg", "the last thing you watched")
        XCTAssertTrue(month.rows(on: 13).isEmpty)
    }

    func testOtherMonthsAndUndatedNeverAppear() {
        let month = december([ep(1, nil), ep(2, "garbage"), film("a", "2026-11-30T20:00:00Z"), film("b", "2027-01-01T06:00:00Z")])
        XCTAssertTrue(month.days.allSatisfy { $0.count == 0 && $0.posterPath == nil })
        XCTAssertNil(month.newestDay)
    }

    func testRewatchesSaySo() {
        var again = ep(4, "2026-12-01T20:00:00Z")
        again.isRewatch = true
        again.episodeName = "Pilot"
        XCTAssertEqual(december([again]).rows(on: 1).first?.detail, "S1 E4 Pilot, again")
    }
}
