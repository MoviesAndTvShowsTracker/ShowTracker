import XCTest

/// Day one against the real catalogue: pick two shows, say where you are, stop before anything is saved.
@MainActor
final class StarterTests: XCTestCase {
    func testPickingAndPlacing() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-startTab=starter", "-apiBaseURL", "http://localhost:5001"]
        app.launch()
        XCTAssertTrue(app.buttons["Skip for now"].waitForExistence(timeout: 15))
        app.buttons["Breaking Bad"].tap()
        app.buttons["The Sopranos"].tap()
        XCTAssertTrue(app.buttons["Continue with 2 shows"].waitForExistence(timeout: 3))
        shot("sta-1")
        app.buttons["Continue with 2 shows"].tap()
        let strip = app.otherElements["seasonStrip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Just starting"].isSelected)
        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Just starting season 3"].waitForExistence(timeout: 5))
        let fourth = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Episode 4,'")).firstMatch
        XCTAssertTrue(fourth.waitForExistence(timeout: 10))
        fourth.tap()
        shot("sta-2")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.buttons["Go to Home"].waitForExistence(timeout: 5))
        shot("sta-3")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 5))
        XCTAssertTrue(fourth.waitForExistence(timeout: 10))
        XCTAssertTrue(fourth.isSelected)
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
