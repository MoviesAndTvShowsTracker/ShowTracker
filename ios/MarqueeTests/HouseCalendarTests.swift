import XCTest
@testable import Marquee

final class HouseCalendarTests: XCTestCase {
    /// Phones in Thailand count 2026 as 2569. The server doesn't.
    func testABuddhistPhoneStillAsksForTheRightYear() {
        var thai = Calendar(identifier: .buddhist)
        thai.timeZone = TimeZone(identifier: "Asia/Bangkok")!
        thai.firstWeekday = 2
        let date = ISODate.parse("2026-12-23T12:00:00Z")!
        XCTAssertEqual(HomeFeedLogic.key(date, thai), "2569-12-23", "what went wrong")
        let house = Calendar.house(like: thai)
        XCTAssertEqual(HomeFeedLogic.key(date, house), "2026-12-23")
        XCTAssertEqual(HomeFeedLogic.day("2026-12-23", house), house.startOfDay(for: date))
        XCTAssertEqual(house.firstWeekday, 2)
        XCTAssertEqual(house.timeZone, thai.timeZone)
    }
}
