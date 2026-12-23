import XCTest
@testable import Marquee

final class GlideTests: XCTestCase {
    func testItGetsThereAndRests() {
        var glide = Glide(3)
        XCTAssertEqual(glide.value(at: 100), 3)
        XCTAssertTrue(glide.isResting(at: 100))
        glide.move(to: 10, at: 100)
        XCTAssertEqual(glide.value(at: 100), 3, accuracy: 0.001)
        XCTAssertFalse(glide.isResting(at: 100.1))
        XCTAssertEqual(glide.value(at: 105), 10, accuracy: 0.001)
        XCTAssertTrue(glide.isResting(at: 105))
    }

    func testChangingItsMindMidwayDoesntJump() {
        var glide = Glide(0)
        glide.move(to: 10, at: 0)
        let place = glide.value(at: 0.12), speed = glide.velocity(at: 0.12)
        XCTAssertGreaterThan(speed, 0)
        glide.move(to: -5, at: 0.12)
        XCTAssertEqual(glide.value(at: 0.12), place, accuracy: 0.001)
        XCTAssertEqual(glide.velocity(at: 0.12), speed, accuracy: 0.001)
        XCTAssertGreaterThan(glide.value(at: 0.13), place, "it carries on before it turns back")
        XCTAssertEqual(glide.value(at: 5), -5, accuracy: 0.001)
    }

    func testAFlickCarriesItsSpeed() {
        var slow = Glide(0), fast = Glide(0)
        slow.move(to: 5, at: 0)
        fast.move(to: 5, at: 0, velocity: 40)
        XCTAssertGreaterThan(fast.value(at: 0.05), slow.value(at: 0.05))
        XCTAssertEqual(fast.value(at: 5), 5, accuracy: 0.001)
    }

    func testHoldingIsExact() {
        var glide = Glide(0)
        glide.move(to: 10, at: 0)
        glide.hold(4.2)
        XCTAssertEqual(glide.value(at: 0.1), 4.2)
        XCTAssertTrue(glide.isResting(at: 0.1))
    }

    func testWhereAFlickLands() {
        XCTAssertEqual(Glide.landing(from: 5, velocity: 0, in: 0...9), 5)
        XCTAssertEqual(Glide.landing(from: 5.4, velocity: 0, in: 0...9), 5)
        XCTAssertEqual(Glide.landing(from: 5, velocity: 10, in: 0...9), 7)
        XCTAssertEqual(Glide.landing(from: 5, velocity: -900, in: 0...9), 0)
        XCTAssertEqual(Glide.landing(from: 5, velocity: 900, in: 0...9), 9)
    }
}
