import XCTest
@testable import Marquee

final class SeatPlanTests: XCTestCase {
    private let size = CGSize(width: 390, height: 318)
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/Toronto")!
        return calendar
    }()

    /// Something most nights: the fullest a house gets.
    private var full: HouseNights {
        var logged: [String: Int] = [:]
        for month in 1...12 { for day in 1...28 { logged[String(format: "2026-%02d-%02d", month, day)] = 20 + (month * day * 7) % 200 } }
        logged["2026-03-30"] = 9000
        return HouseNights(HouseNightsTests.house(today: "2026-12-23", logged: logged, months: ("2011-01", Array(repeating: 90, count: 192))), Self.calendar)!
    }

    private func shown(_ plan: SeatPlan) -> [SeatPlan.Frame] { plan.frames.filter { $0.alpha > 0 } }

    /// Deleting a stray old log takes whole years off the front while the old picture is still up.
    func testAnOldPictureOfALongerDiaryIsSafe() {
        let before = full, plan = SeatPlan(before, .all, .calendar, size)
        let after = HouseNights(HouseNightsTests.house(today: "2026-12-23", months: ("2026-01", Array(repeating: 90, count: 12))), Self.calendar)!
        for x in stride(from: 0.0, to: 390, by: 20) { for y in stride(from: 0.0, to: 318, by: 20) { _ = plan.seat(at: CGPoint(x: x, y: y), after) } }
    }

    func testEverySeatFitsInEveryArrangement() {
        let house = full
        for size in [size, CGSize(width: 320, height: 318), CGSize(width: 350, height: 150), CGSize(width: 900, height: 318)] {
            for range in StatsRangeKey.allCases {
                for order in SeatOrder.allCases {
                    for frame in shown(SeatPlan(house, range, order, size)) {
                        let box = frame.rect
                        XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1).contains(box), "\(range) \(order) \(size) \(box)")
                    }
                }
            }
        }
    }

    func testNoTwoSeatsOverlap() {
        for range in StatsRangeKey.allCases {
            for order in SeatOrder.allCases {
                let boxes = shown(SeatPlan(full, range, order, size)).map { $0.rect.insetBy(dx: 0.2, dy: 0.2) }
                for i in boxes.indices { for j in boxes.indices where j > i { XCTAssertFalse(boxes[i].intersects(boxes[j]), "\(range) \(order) \(boxes[i]) \(boxes[j])") } }
            }
        }
    }

    func testHowManySeats() {
        func count(_ range: StatsRangeKey, _ order: SeatOrder = .calendar) -> Int { shown(SeatPlan(full, range, order, size)).count }
        XCTAssertEqual(count(.week), 7)
        XCTAssertEqual(count(.month), 31)
        XCTAssertEqual(count(.year), 365)
        XCTAssertEqual(count(.all), 192)
        // Only nights with something on them, and never the import, once they're sorted.
        XCTAssertEqual(count(.year, .longest), full.nights(in: .year).filter { $0.minutes > 0 }.count - 1)
        XCTAssertEqual(count(.year, .weekdays), full.nights(in: .year).filter { $0.minutes > 0 }.count)
    }

    func testLongestRunsDownhill() {
        let plan = SeatPlan(full, .year, .longest, size)
        let heights = shown(plan).sorted { $0.x < $1.x }.map(\.height)
        XCTAssertEqual(heights, heights.sorted(by: >))
    }

    func testTheSameSeatKeepsItsPlaceInTheList() {
        let house = full
        XCTAssertEqual(SeatPlan(house, .week, .calendar, size).frames.count, SeatPlan(house, .all, .calendar, size).frames.count)
        XCTAssertEqual(SeatPlan(house, .year, .calendar, size).frames.count, house.nights.count + house.months.count)
    }

    func testTheSeatUnderYourFinger() {
        let house = full, plan = SeatPlan(house, .year, .calendar, size)
        let place = house.nights.firstIndex { $0.key == "2026-03-10" }!
        let frame = plan.frames[place]
        XCTAssertEqual(plan.seat(at: CGPoint(x: frame.x, y: frame.y), house), place)
        XCTAssertNil(plan.seat(at: CGPoint(x: -200, y: -200), house))
        // An empty night has nothing to read, so the nearest lit one answers.
        let empty = house.nights.firstIndex { $0.key == "2026-03-29" }!
        XCTAssertNotEqual(plan.seat(at: CGPoint(x: plan.frames[empty].x, y: plan.frames[empty].y), house), empty)
    }

    func testAnEmptyHouse() {
        let house = HouseNights(HouseNightsTests.house(today: "2026-01-01"), Self.calendar)!
        for range in StatsRangeKey.allCases { for order in SeatOrder.allCases { _ = SeatPlan(house, range, order, size) } }
        XCTAssertEqual(shown(SeatPlan(house, .year, .calendar, size)).count, 365)
        _ = SeatPlan(house, .year, .calendar, .zero)
    }
}
