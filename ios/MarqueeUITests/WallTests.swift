import XCTest

/// Pinching the poster wall, on the lab screen (`-startTab=wall`).
final class WallTests: XCTestCase {
    private var app: XCUIApplication!
    private var wall: XCUIElement { app.collectionViews["wall"] }

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-startTab=wall"]
        app.launch()
        XCTAssertTrue(wall.cells.firstMatch.waitForExistence(timeout: 20))
    }

    func testPinchLandsOnWholeSizes() {
        let three = wall.cells.element(boundBy: 0).frame.width
        XCTAssertEqual(three, (app.frame.width - 32 - 16) / 3, accuracy: 1)
        sleep(1)
        wall.pinch(withScale: 0.5, velocity: -1)
        sleep(1)
        let smaller = wall.cells.element(boundBy: 0).frame.width
        XCTAssertLessThan(smaller, three - 20)
        let sizes = [(12.0, 1.0), (8, 2), (5, 4)].map { (app.frame.width - 32 - $0.1 * ($0.0 - 1)) / $0.0 }
        XCTAssertTrue(sizes.contains { abs($0 - smaller) < 1 }, "\(smaller) is between sizes")
        wall.pinch(withScale: 4, velocity: 4)
        sleep(1)
        XCTAssertGreaterThan(wall.cells.element(boundBy: 0).frame.width, smaller + 20)
    }

    func testSortKeepsWorkingWhilePinching() {
        wall.swipeUp(velocity: .fast)
        wall.pinch(withScale: 0.6, velocity: -1)
        wall.swipeDown(velocity: .fast)
        wall.swipeDown(velocity: .fast)
        app.buttons["Sort"].tap()
        wall.cells.element(boundBy: 2).tap()
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertGreaterThan(wall.cells.count, 5)
    }
}
