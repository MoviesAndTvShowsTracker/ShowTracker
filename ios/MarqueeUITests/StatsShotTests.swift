import XCTest

/// Walks every range of Stats and the share picture. Needs the simulator signed in to an account with logs.
final class StatsShotTests: XCTestCase {
    func testStatsPage() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-startTab=stats", "-apiBaseURL", "http://localhost:5001"]
        app.launch()
        XCTAssertTrue(app.buttons["Week"].waitForExistence(timeout: 20))
        app.buttons["January"].tap()
        XCTAssertTrue(app.buttons["January"].isSelected)
        XCTAssertFalse(app.buttons["November"].isSelected)
        shot("stats-year")
        app.swipeUp()
        shot("stats-year2")
        app.swipeDown(velocity: .fast)
        for range in ["Week", "Month", "All time"] {
            app.buttons[range].tap()
            XCTAssertTrue(app.buttons[range].isSelected)
            sleep(1)
            shot("stats-\(range.prefix(3))")
        }
        app.buttons["Share"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Preview.'")).firstMatch.waitForExistence(timeout: 5))
        sleep(4)
        shot("stats-share")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
