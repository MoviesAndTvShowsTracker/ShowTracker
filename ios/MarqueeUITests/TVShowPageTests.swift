import XCTest

/// The show page end to end, against a local server, on a show the demo account hasn't started.
/// Everything it logs is taken back again.
final class TVShowPageTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testSlideLogAheadAndUndo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-previewTVDetail=1416", "-apiBaseURL", "http://localhost:5001", "-marquee.appearance", "light"]
        app.launch()

        let episodes = app.buttons["Episodes"]
        XCTAssertTrue(episodes.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["23 seasons, since 2005"].waitForExistence(timeout: 20), "needs the local server and the demo account")
        episodes.tap()

        let strip = app.descendants(matching: .any)["seasonStrip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["episode-1-1"].waitForExistence(timeout: 10))
        attach(app, "1-first-season")

        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: strip.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        XCTAssertTrue(app.buttons["episode-14-1"].waitForExistence(timeout: 10), "slid to season 14")
        attach(app, "2-season-14")
        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap()

        let third = app.buttons["episode-1-3"]
        XCTAssertTrue(third.waitForExistence(timeout: 5))
        third.tap()
        XCTAssertTrue(app.staticTexts["3 episodes logged"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["episode-1-1"].isSelected && third.isSelected)
        XCTAssertFalse(app.buttons["episode-1-4"].isSelected)
        attach(app, "3-logged-three")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["3 episodes logged"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["episode-1-1"].isSelected)
        sleep(3)

        app.swipeUp()
        attach(app, "4-folded")
        XCTAssertTrue(strip.isHittable, "the strip stays when the picture folds away")
        app.swipeDown()
        app.swipeDown()
        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Mark season 1 watched"].waitForExistence(timeout: 5))
        attach(app, "5-more")
    }
}
