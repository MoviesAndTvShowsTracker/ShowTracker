import XCTest

/// Needs the local API and a signed-in simulator, so it's skipped unless RUN_LIVE is set.
@MainActor
final class OfflineLogTests: XCTestCase {
    func testLogWithoutASignalSurvivesForceQuit() throws {
        guard ProcessInfo.processInfo.environment["RUN_LIVE"] == "1" else { throw XCTSkip("needs a signed-in simulator") }
        continueAfterFailure = false
        let app = open(port: 5001)
        let marks = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark ' AND label CONTAINS ' episode '"))
        XCTAssertTrue(marks.firstMatch.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 4)
        app.terminate()

        _ = open(port: 9)
        XCTAssertTrue(marks.firstMatch.waitForExistence(timeout: 20))
        let label = marks.firstMatch.label
        print("LOGGED: \(label)")
        for _ in 0..<4 where !marks.firstMatch.isHittable { app.swipeUp(velocity: .slow) }
        marks.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Saved on your phone. It'll sync when you're back."].waitForExistence(timeout: 30))
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "off-1"
        picture.lifetime = .keepAlways
        add(picture)
        Thread.sleep(forTimeInterval: 2)
        app.terminate()

        _ = open(port: 9)
        XCTAssertTrue(marks.firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons[label].exists, "still logged after a restart")
        app.terminate()

        _ = open(port: 5001)
        Thread.sleep(forTimeInterval: 8)
        XCTAssertFalse(app.buttons[label].exists)
    }

    private func open(port: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-startTab=home", "-apiBaseURL", "http://localhost:\(port)"]
        app.launch()
        return app
    }
}
