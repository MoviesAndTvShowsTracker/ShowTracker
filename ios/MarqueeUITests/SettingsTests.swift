import XCTest

/// Every page behind the gear opens, and deleting an account asks twice.
@MainActor
final class SettingsTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting", "-startTab=you", "-apiBaseURL", "http://localhost:9"]
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testEveryPageOpensAndComesBack() {
        shot("set-1")
        for (row, page) in [("Your streaming services", "Services"), ("Bring in TV Time", "TV Time"), ("Export everything", "Export"),
                            ("Name and email", "Name and email"), ("Password", "Password"), ("Credits", "Credits")] {
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch
            for _ in 0..<4 where !button.isHittable || button.frame.maxY > app.frame.height - 110 { app.swipeUp(velocity: .slow) }
            if row == "Credits" { shot("set-2") }
            button.tap()
            XCTAssertTrue(app.navigationBars[page].waitForExistence(timeout: 5), page)
            shot("set-\(page.prefix(6))")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        }
    }

    func testDeletingAsksTwice() {
        let delete = app.buttons["Delete account"]
        for _ in 0..<5 where !delete.isHittable || delete.frame.maxY > app.frame.height - 110 { app.swipeUp() }
        delete.tap()
        app.alerts["Delete your account?"].buttons["Continue"].tap()
        XCTAssertTrue(app.alerts["Are you sure?"].waitForExistence(timeout: 5))
        app.alerts["Are you sure?"].buttons["Keep it"].tap()
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
