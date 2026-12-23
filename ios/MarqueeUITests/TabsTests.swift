import XCTest

/// The five tabs, a link into one of them, and tapping a tab twice. Reads only; needs a signed-in simulator.
final class TabsTests: XCTestCase {
    func testLinkOpensAShowAndTheTabTakesYouBack() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-apiBaseURL", "http://localhost:5001"]
        app.launch()
        guard app.tabBars.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("Sign in on this simulator first.") }
        XCTAssertEqual(app.tabBars.buttons.allElementsBoundByIndex.map { $0.label }, ["Home", "Library", "Diary", "Search", "You"])

        app.open(URL(string: "marquee://show/1396")!)
        let title = app.staticTexts["Breaking Bad"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Library"].isSelected)

        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.navigationBars["TV library"].waitForExistence(timeout: 5))
        XCTAssertFalse(title.isHittable)
    }
}
