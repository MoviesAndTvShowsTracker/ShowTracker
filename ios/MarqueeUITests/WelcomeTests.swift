import XCTest

/// The way in: one question at a time, and nothing typed is lost.
@MainActor
final class WelcomeTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting", "-startTab=welcome", "-apiBaseURL", "http://localhost:9"]
        app.launch()
        XCTAssertTrue(app.buttons["Use email"].waitForExistence(timeout: 10))
    }

    func testEmailThenPasswordAndNothingIsLost() {
        shot("wel-1")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)).press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)))
        shot("wel-2")
        app.buttons["Use email"].tap()
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5), app.debugDescription)
        email.typeText("ann@mail")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["That doesn't look like an email. Check for a typo."].waitForExistence(timeout: 3))
        shot("wel-3")
        email.typeText(".com")
        app.buttons["Next"].tap()
        let password = app.secureTextFields["Password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.typeText("secret1")
        app.buttons["Sign in"].tap()
        XCTAssertTrue(app.staticTexts["No connection. Try again when you're back online."].waitForExistence(timeout: 12))
        XCTAssertEqual((password.value as? String)?.count, 7, "what was typed is still there")
        shot("wel-4")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        XCTAssertEqual(email.value as? String, "ann@mail.com")
        app.buttons["Next"].tap()
        app.buttons["Forgot password?"].tap()
        XCTAssertTrue(app.buttons["Send the link"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Email"].firstMatch.value as? String, "ann@mail.com")
        shot("wel-5")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
