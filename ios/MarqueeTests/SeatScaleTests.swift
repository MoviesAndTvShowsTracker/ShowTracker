import XCTest
@testable import Marquee

final class SeatScaleTests: XCTestCase {
    func testWords() {
        XCTAssertEqual([0, 0.5, 1.5, 2, 3.5, 4.5, 5].map(SeatScale.word),
            ["Tap a seat", "Walked out", "Not for me", "It was fine", "Liked it", "Loved it", "A favourite"])
    }

    /// Seats are centred at -62, -31, 0, 31 and 62 degrees.
    func testAngles() {
        XCTAssertEqual(SeatScale.rating(atAngle: 0), 3)
        XCTAssertEqual(SeatScale.rating(atAngle: -8), 2.5)
        XCTAssertEqual(SeatScale.rating(atAngle: -80), 0.5)
        XCTAssertEqual(SeatScale.rating(atAngle: -95), 0)
        XCTAssertEqual(SeatScale.rating(atAngle: 90), 5)
    }

    func testSpoken() {
        XCTAssertEqual(SeatScale.spoken(4.5), "Rated 4 and a half out of 5")
        XCTAssertEqual(SeatScale.spoken(0.5), "Rated half out of 5")
        XCTAssertEqual(SeatScale.spoken(3), "Rated 3 out of 5")
        XCTAssertEqual(SeatScale.spoken(0), "Not rated")
    }

    func testFillPerSeat() {
        XCTAssertEqual((0..<5).map { SeatScale.fill(seat: $0, rating: 3.5) }, [1, 1, 1, 0.5, 0])
    }
}
