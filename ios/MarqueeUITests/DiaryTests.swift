import XCTest

/// Pages the diary, swipes a log and opens Notes. Saves nothing; needs a signed-in simulator.
final class DiaryTests: XCTestCase {
    func testMonthsRowsAndNotes() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-apiBaseURL", "http://localhost:5001", "-startTab=diary"]
        app.launch()
        guard app.tabBars.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("Sign in on this simulator first.") }
        let back = app.buttons["Previous month"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Next month"].isEnabled)
        sleep(2)
        shot("d-now")
        let name = Date.now.formatted(.dateTime.month(.wide))
        XCTAssertTrue(app.buttons["\(name) 1"].isHittable)

        // Back to a month with something in it.
        let logged = app.buttons.matching(NSPredicate(format: "value ENDSWITH 'logged' AND label != 'Previous month'"))
        func day() -> XCUIElement? { logged.allElementsBoundByIndex.first { $0.isHittable } }
        for _ in 0..<12 {
            back.tap()
            sleep(1)
            if day() != nil { break }
        }
        XCTAssertTrue(app.buttons["Today"].exists)
        shot("d-past")
        try XCTUnwrap(day()).tap()
        sleep(1)
        let row = app.cells.element(boundBy: 2)
        row.swipeLeft()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 3))
        shot("d-swipe")
        app.buttons["Edit"].tap()
        sleep(1)
        shot("d-edit")
        app.swipeDown(velocity: .fast)
        app.buttons["Today"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Next month"].isEnabled)

        app.buttons["Notes"].tap()
        XCTAssertTrue(app.staticTexts["Your notes"].waitForExistence(timeout: 5))
        sleep(2)
        shot("d-notes")
    }

    /// Sample data: two episodes of one show today.
    func testEpisodesOfOneShowOpenUp() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-startTab=diary"]
        app.launch()
        guard app.tabBars.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("Sign in on this simulator first.") }
        let group = app.buttons.matching(NSPredicate(format: "label ENDSWITH '2 episodes'")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 5))
        group.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'S2 E3'")).firstMatch.waitForExistence(timeout: 3))
        sleep(1)
        shot("d-group")
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/marquee-shots/\(name).png"))
    }
}
