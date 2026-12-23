import XCTest
@testable import Marquee

final class HouseNightsTests: XCTestCase {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    /// `logged` is minutes by day; the arrays run from 1 January last year to today, like the server's.
    static func house(today: String, logged: [String: Int] = [:], names: [String: [String]] = [:], months: (String, [Int])? = nil) -> StatsHouse {
        let year = Int(today.prefix(4))!
        var day = date("\(year - 1)-01-01"), mins: [Int] = []
        while key(day) <= today {
            mins.append(logged[key(day)] ?? 0)
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return StatsHouse(today: today, days: .init(start: "\(year - 1)-01-01", mins: mins), names: names, months: months.map { .init(start: $0.0, mins: $0.1) }, then: nil, genres: nil, everyone: nil)
    }

    static func date(_ key: String) -> Date {
        let parts = key.split(separator: "-").map { Int($0)! }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }

    private static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func nights(_ today: String, _ logged: [String: Int] = [:], names: [String: [String]] = [:], months: (String, [Int])? = nil) -> HouseNights {
        HouseNights(Self.house(today: today, logged: logged, names: names, months: months), Self.calendar)!
    }

    /// Cairo's clocks change at midnight, so stepping day by day lands on 01:00 from then on.
    func testTodayIsNeverTheFuture() {
        var cairo = Self.calendar
        cairo.timeZone = TimeZone(identifier: "Africa/Cairo")!
        let house = HouseNights(Self.house(today: "2026-12-23"), cairo)!
        XCTAssertEqual(house.nights(in: .year).filter(\.future).count, 8)
    }

    func testAYearHasASeatForEveryNight() {
        let house = nights("2026-12-23", ["2026-12-20": 95, "2025-12-20": 60])
        let year = house.nights(in: .year)
        XCTAssertEqual(year.count, 365)
        XCTAssertEqual(year.filter { $0.minutes > 0 }.map(\.key), ["2026-12-20"])
        XCTAssertEqual(year.filter(\.future).count, 8)
        XCTAssertEqual(nights("2028-03-01").nights(in: .year).count, 366)
    }

    func testAMonthAndAWeek() {
        let house = nights("2026-12-23")
        XCTAssertEqual(house.nights(in: .month).count, 31)
        XCTAssertEqual(house.nights(in: .week).map(\.key), (21...27).map { "2026-12-\($0)" })
    }

    func testAWeekCanSpanTwoYears() {
        let january = nights("2027-01-02", ["2026-12-30": 50])
        XCTAssertEqual(january.nights(in: .week).map(\.key), ["2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03"])
        XCTAssertEqual(january.nights(in: .week)[2].minutes, 50)
        XCTAssertEqual(january.nights(in: .year).count, 365)
        let december = nights("2026-12-30")
        XCTAssertEqual(december.nights(in: .week).last?.key, "2027-01-03")
        XCTAssertEqual(december.nights(in: .week).last?.future, true)
    }

    func testMonthsFillWholeYearsAndKeepTheLastSixteen() {
        let house = nights("2026-12-23", months: ("2025-11", [100, 0] + Array(repeating: 10, count: 12)))
        XCTAssertEqual(house.months.count, 24)
        XCTAssertEqual(house.months.first?.year, 2025)
        XCTAssertEqual(house.months[10].minutes, 100)
        XCTAssertEqual(nights("2026-12-23", months: ("1990-01", Array(repeating: 5, count: 37 * 12))).months.count, 16 * 12)
        XCTAssertTrue(nights("2026-12-23").months.isEmpty)
    }

    func testTheLineUnderTheHours() {
        let house = nights("2026-12-23", ["2026-12-04": 60, "2026-12-11": 90, "2026-12-12": 320], months: ("2024-01", Array(repeating: 600, count: 12) + Array(repeating: 60, count: 24)))
        XCTAssertEqual(house.line(.year, .calendar), "in 2026, over 3 nights. A seat for each one.")
        XCTAssertTrue(house.line(.month, .calendar).hasSuffix("over 3 nights. A seat for each one."))
        XCTAssertEqual(house.line(.week, .calendar), "this week. A seat for each night.")
        XCTAssertEqual(house.line(.year, .weekdays), "Fridays are your night: 2 of 3.")
        XCTAssertTrue(house.line(.year, .longest).hasPrefix("Your longest was Saturday"))
        XCTAssertTrue(house.line(.year, .longest).hasSuffix(": 5 h 20 min."))
        XCTAssertEqual(house.line(.all, .calendar), "since 2024. A seat for every month; 2024 was your fullest year.")
        XCTAssertEqual(nights("2026-12-23", ["2026-12-04": 60]).line(.year, .calendar), "in 2026, over 1 night. A seat for each one.")
    }

    func testAnImportIsNeverYourLongestNight() {
        let house = nights("2026-12-23", ["2026-03-01": 4000, "2026-04-01": 200])
        XCTAssertTrue(house.line(.year, .longest).hasSuffix(": 3 h 20 min."))
        XCTAssertEqual(house.top, 200)
        let imported = house.nights(in: .year).first { $0.minutes == 4000 }!
        XCTAssertTrue(house.reading(imported).line.hasSuffix(". Logged all at once."))
    }

    func testTouchingASeatReadsThatNight() {
        let house = nights("2026-12-23", ["2026-12-04": 125, "2026-12-05": 40, "2026-12-06": 30, "2026-12-07": 60],
                           names: ["2026-12-04": ["Coco", "Chernobyl"], "2026-12-05": ["Coco"], "2026-12-06": ["A", "B", "C"]])
        let read = house.nights(in: .year).filter { $0.minutes > 0 }.map { house.reading($0) }
        XCTAssertEqual(read[0].big, "2 h 5 min")
        XCTAssertTrue(read[0].line.hasSuffix(". Coco and Chernobyl."))
        XCTAssertTrue(read[1].line.hasSuffix(". Coco."))
        XCTAssertTrue(read[2].line.hasSuffix(". A, B and more."))
        XCTAssertFalse(read[3].line.hasSuffix(".."))
    }

    func testLengths() {
        XCTAssertEqual([45, 60, 125, 120].map(StatsPage.length), ["45 min", "1 h", "2 h 5 min", "2 h"])
    }

    func testBrighterForLonger() {
        XCTAssertEqual([0, 1, 100, 199, 200, 4000].map { HouseNights.level($0, top: 200) }, [nil, 0, 2, 4, 4, 4])
    }

    func testNoHouseNoSeats() {
        XCTAssertNil(HouseNights(nil, Self.calendar))
        XCTAssertNil(HouseNights(StatsHouse(today: nil, days: nil, names: nil, months: nil, then: nil, genres: nil, everyone: nil), Self.calendar))
    }

    func testASeatThatIsGoneHasNoWords() {
        let house = nights("2026-12-23", ["2026-12-20": 95], months: ("2026-12", [95]))
        XCTAssertEqual(house.reading(seat: 353)?.big, StatsPage.length(95))
        XCTAssertEqual(house.reading(seat: 365 + 11)?.line, "in December 2026.")
        XCTAssertNil(house.reading(seat: 365 + 12))
        XCTAssertNil(house.seat(-1))
    }

    /// The server's first answer of the day can still be yesterday's.
    func testYesterdaysAnswerIsNotToday() {
        func stats(_ house: String) throws -> DashboardStats { try JSONDecoder().decode(DashboardStats.self, from: Data("{\(house)}".utf8)) }
        let noon = Self.date("2026-12-23").addingTimeInterval(43200)
        XCTAssertTrue(try stats(#""house":{"today":"2026-12-23"}"#).isToday(noon, Self.calendar))
        XCTAssertFalse(try stats(#""house":{"today":"2026-12-22"}"#).isToday(noon, Self.calendar))
        XCTAssertTrue(try stats("").isToday(noon, Self.calendar), "an older server doesn't say")
    }

    func testABigPhotoIsKeptSmall() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).jpegData(withCompressionQuality: 0.5) { $0.fill(CGRect(x: 0, y: 0, width: 1200, height: 900)) }
        let small = try XCTUnwrap(ProfileAvatarStore.shrink(big))
        XCTAssertEqual(max(small.size.width, small.size.height), 512)
        XCTAssertNil(ProfileAvatarStore.shrink(Data("not a photo".utf8)))
    }
}
