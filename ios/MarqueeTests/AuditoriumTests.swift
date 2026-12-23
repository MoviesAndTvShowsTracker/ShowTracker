import XCTest
@testable import Marquee

final class AuditoriumTests: XCTestCase {
    private let hall = AuditoriumMath()

    func testRowsCurveOutwardAndFillUp() {
        for row in 0..<10 {
            let seats = hall.seats.filter { $0.row == row }
            let radius = 60 + 27 * Double(row)
            XCTAssertEqual(seats.count, Int((radius * 2.1 / 24).rounded()))
            XCTAssertTrue(seats.allSatisfy { $0.radius == radius })
            XCTAssertEqual(seats.first!.angle, -62, accuracy: 0.001)
            XCTAssertEqual(seats.last!.angle, 62, accuracy: 0.001)
        }
    }

    func testEverySeatIsFoundAtItsOwnCentre() {
        for (index, seat) in hall.seats.enumerated() { XCTAssertEqual(hall.seat(at: seat.centre), index) }
    }

    func testBetweenRowsIsNobodysSeat() {
        XCTAssertNil(hall.seat(at: CGPoint(x: 0, y: -(60 + 27 * 3 - 4))))
        XCTAssertNil(hall.seat(at: .zero))
        XCTAssertNil(hall.seat(at: CGPoint(x: 0, y: -900)))
        XCTAssertNil(hall.seat(at: CGPoint(x: 0, y: 200)))
    }

    func testShufflingKeepsEverySeatOnceAndIsAlwaysTheSame() {
        let order = hall.order(from: .shuffled(seed: 7))
        XCTAssertEqual(order.sorted(), Array(hall.seats.indices))
        XCTAssertNotEqual(order, Array(hall.seats.indices))
        XCTAssertEqual(order, AuditoriumMath().order(from: .shuffled(seed: 7)))
        XCTAssertNotEqual(order, hall.order(from: .shuffled(seed: 8)))
    }

    func testFromTheScreenFillsTheFrontRowFirst() {
        let rows = hall.order(from: .screen).map { hall.seats[$0].row }
        XCTAssertEqual(rows, rows.sorted())
        XCTAssertEqual(rows.count, hall.seats.count)
    }
}
