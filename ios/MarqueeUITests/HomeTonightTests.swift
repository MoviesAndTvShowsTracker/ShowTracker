import XCTest

/// Drags the dial, logs tonight's pick and takes it back. Writes to the diary it's signed in to,
/// so it only runs with `TEST_RUNNER_HOME_WRITES=1`, on the demo account.
final class HomeTonightTests: XCTestCase {
    func testDialLogAndUndo() throws {
        guard ProcessInfo.processInfo.environment["HOME_WRITES"] == "1" else { throw XCTSkip("Writes to a diary") }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-apiBaseURL", "http://localhost:5001", "-home.nudgeOffered", "NO"]
        app.launch()
        let dial = app.otherElements["Time you have"].firstMatch
        XCTAssertTrue(dial.waitForExistence(timeout: 15))
        let left = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        left.press(forDuration: 0.05, thenDragTo: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        XCTAssertEqual(dial.value as? String, "As long as you like")
        shot("home-1-end")
        dial.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.5)).tap()

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark '")).firstMatch.tap()
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        shot("home-2-logged")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))

        app.swipeUp()
        sleep(1)
        shot("home-3-week")
        let days = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tomorrow'"))
        days.firstMatch.tap()
        sleep(1)
        shot("home-4-tomorrow")
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/marquee-shots/\(name).png"))
    }
}

/// Home and Up next with sample shows. Saves nothing.
final class HomeSampleTests: XCTestCase {
    func testWeekAndUpNext() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-apiBaseURL", "http://localhost:5001", "-home.nudgeOffered", "NO"]
        app.launch()
        guard app.tabBars.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("Sign in on this simulator first.") }
        app.swipeUp(); app.swipeUp()
        app.buttons["Tomorrow \(Calendar.current.component(.day, from: Date().addingTimeInterval(86_400)))"].tap()
        XCTAssertTrue(app.staticTexts["Peacemaker"].waitForExistence(timeout: 3) || app.buttons.matching(NSPredicate(format: "label CONTAINS 'Peacemaker'")).firstMatch.exists)
        sleep(2)
        shot("sample-week")
        app.swipeDown()
        app.buttons["All 5"].tap()
        app.buttons["Nearly done"].tap()
        sleep(1)
        shot("sample-upnext")
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/marquee-shots/\(name).png"))
    }
}
