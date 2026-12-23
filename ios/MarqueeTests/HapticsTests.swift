import XCTest
@testable import Marquee

final class HapticsTests: XCTestCase {
    func testTicksAreLimitedTo30ms() {
        var l = TickLimiter()
        XCTAssertEqual([0, 0.010, 0.029, 0.031, 0.062].map { l.allow(at: $0) }, [true, false, false, true, true])
    }
}
