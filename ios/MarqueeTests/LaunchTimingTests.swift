import XCTest
@testable import Marquee

final class LaunchTimingTests: XCTestCase {
    func testWaitsForMinimumWhenRestoredEarly() throws {
        let delay = try XCTUnwrap(LaunchTiming.revealDelay(elapsed: 0.2, restored: true))
        XCTAssertEqual(delay, 0.15, accuracy: 0.001)
    }

    func testRevealsImmediatelyAfterMinimum() {
        XCTAssertEqual(LaunchTiming.revealDelay(elapsed: 0.9, restored: true), 0)
    }

    func testKeepsWaitingWhileRestoring() {
        XCTAssertNil(LaunchTiming.revealDelay(elapsed: 0.9, restored: false))
    }

    func testRevealCapsAtMaximum() {
        XCTAssertEqual(LaunchTiming.revealDelay(elapsed: 1.5, restored: false), 0)
        XCTAssertEqual(LaunchTiming.revealDelay(elapsed: 3, restored: false), 0)
    }

    func testSeatsLightFromTheMiddleOutwards() {
        let half = HouseMarkGeometry.seats.map { HouseMarkGeometry.brightness(of: $0, lit: 0.5) }
        let byStep = zip(HouseMarkGeometry.seats, half).sorted { $0.0.step < $1.0.step }.map(\.1)
        XCTAssertEqual(byStep, byStep.sorted(by: >))
        XCTAssertEqual(byStep.first, 1)
        XCTAssertEqual(byStep.last, 0)
        XCTAssertTrue(HouseMarkGeometry.seats.allSatisfy { HouseMarkGeometry.brightness(of: $0, lit: 0) == 0 })
        XCTAssertTrue(HouseMarkGeometry.seats.allSatisfy { HouseMarkGeometry.brightness(of: $0, lit: 1) == 1 })
    }
}
