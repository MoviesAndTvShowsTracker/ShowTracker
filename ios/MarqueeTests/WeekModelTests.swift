import XCTest
@testable import Marquee

final class WeekModelTests: XCTestCase {
    private func calendar(_ zone: String = "America/New_York") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        c.locale = Locale(identifier: "en_US")
        return c
    }

    private func ep(_ id: Int, _ day: String, _ n: Int = 1, season: Int = 5, name: String? = nil, count: Int? = nil) -> AgendaEpisode {
        AgendaEpisode(tvId: id, title: "Show \(id)", posterPath: nil, season: season, episode: n, episodeName: name, airDate: day, kind: "airing", dayCount: count)
    }

    private func week(_ y: Int, _ m: Int, _ d: Int, _ agenda: [AgendaEpisode] = []) -> WeekModel {
        let cal = calendar()
        return WeekModel(agenda: agenda, today: cal.date(from: DateComponents(year: y, month: m, day: d, hour: 23))!, calendar: cal)
    }

    func testSevenDaysFromToday() {
        let days = week(2026, 12, 22).days
        XCTAssertEqual(days.map(\.number), [22, 23, 24, 25, 26, 27, 28])
        XCTAssertEqual(days.map(\.short), ["Tue", "Wed", "Thu", "Fri", "Sat", "Sun", "Mon"])
        XCTAssertEqual(days.map(\.title), ["Tonight", "Tomorrow", "Thursday", "Friday", "Saturday", "Sunday", "Monday"])
        XCTAssertTrue(days.allSatisfy(\.shows.isEmpty))
    }

    func testAcrossAMonthEndAndTheClockChange() {
        XCTAssertEqual(week(2026, 12, 29).days.map(\.key).suffix(4), ["2027-01-01", "2027-01-02", "2027-01-03", "2027-01-04"])
        XCTAssertEqual(week(2026, 10, 30).days.map(\.number), [30, 31, 1, 2, 3, 4, 5])
        XCTAssertEqual(week(2027, 3, 12).days.map(\.number), [12, 13, 14, 15, 16, 17, 18])
    }

    func testSeveralEpisodesOfOneShowAreOneRow() {
        let days = week(2026, 12, 22, [ep(1, "2026-12-22", 1), ep(1, "2026-12-22", 2), ep(2, "2026-12-22", 4, season: 6, name: "Home"), ep(3, "2026-12-23", count: 8)]).days
        XCTAssertEqual(days[0].shows.map(\.detail), ["S5, 2 episodes", "S6 E4, Home"])
        XCTAssertEqual(days[1].shows.map(\.detail), ["S5, 8 episodes"])
    }

    func testAnythingPastSevenDaysIsLeftOut() {
        let days = week(2026, 12, 22, [ep(1, "2026-12-28"), ep(2, "2026-12-29"), ep(3, "2026-12-21")]).days
        XCTAssertEqual(days.flatMap(\.shows).map(\.tvId), [1])
    }
}
