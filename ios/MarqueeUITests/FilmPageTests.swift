import XCTest

/// The film page end to end, against a local server, on a film the demo account has seen once.
/// Everything it logs is taken back again.
final class FilmPageTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func open(api: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-previewMovieDetail=27205", "-apiBaseURL", api, "-marquee.appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["You've seen it once"].waitForExistence(timeout: 20), "needs the local server and the demo account")
        return app
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testWatchedThenRateItThenRemove() throws {
        let app = open(api: "http://localhost:5001")
        app.buttons["Watched again"].tap()
        XCTAssertTrue(app.staticTexts["Logged today"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You've seen it twice"].exists)
        attach(app, "film-1-logged")

        app.buttons["Rate it"].firstMatch.tap()
        let note = app.descendants(matching: .any)["Note"].firstMatch
        XCTAssertTrue(app.buttons["Save to diary"].waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Still spinning")
        attach(app, "film-2-writing")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.alerts["Keep writing?"].waitForExistence(timeout: 5), "unsaved writing asks first")
        app.alerts.buttons["Keep writing"].tap()
        app.buttons["Save to diary"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Still spinning'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        attach(app, "film-3-saved")

        row.tap()
        app.buttons["Remove"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["You've seen it once"].waitForExistence(timeout: 10))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        sleep(2)
    }

    /// Logged and then rated with no signal: both arrive later, as one watch.
    @MainActor
    func testRatingALogThatIsStillOnThePhone() throws {
        open(api: "http://localhost:5001").terminate()
        var app = open(api: "http://localhost:9")
        app.buttons["Watched again"].tap()
        XCTAssertTrue(app.buttons["Rate it"].firstMatch.waitForExistence(timeout: 30))
        app.buttons["Rate it"].firstMatch.tap()
        let note = app.descendants(matching: .any)["Note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("From a plane")
        app.buttons["Save to diary"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'From a plane'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        attach(app, "film-5-offline")
        app.terminate()

        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-previewMovieDetail=27205", "-apiBaseURL", "http://localhost:5001", "-marquee.appearance", "light"]
        app.launch()
        XCTAssertTrue(app.staticTexts["You've seen it twice"].waitForExistence(timeout: 20))
        sleep(4)
        XCTAssertTrue(app.staticTexts["You've seen it twice"].exists, "one watch arrived, not two")
        XCTAssertTrue(row.exists)
        attach(app, "film-6-synced")
        row.tap()
        app.buttons["Remove"].tap()
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["You've seen it once"].waitForExistence(timeout: 10))
        sleep(2)
    }

    /// The film was opened before, so it's on the phone; this time the server refuses everything.
    /// Without a signal the log would wait and send later: see OfflineLogTests.
    @MainActor
    func testAFailedSaveKeepsWhatYouWrote() throws {
        open(api: "http://localhost:5001").terminate()
        let app = open(api: "http://localhost:5001/nowhere")
        app.buttons["Watched again"].press(forDuration: 1.2)
        app.buttons["Rate and note"].tap()
        let note = app.descendants(matching: .any)["Note"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("Do not lose me")
        app.buttons["Save to diary"].tap()
        XCTAssertTrue(app.staticTexts["That didn't save. Check your connection and have another go."].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Save to diary"].waitForExistence(timeout: 5))
        attach(app, "film-4-failed")
        let kept = app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Do not lose me'")).firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 5))
    }
}
