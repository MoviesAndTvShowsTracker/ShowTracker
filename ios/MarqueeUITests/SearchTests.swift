import XCTest

/// Search end to end against a local server: discover, type, change your mind, browse.
final class SearchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func open(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-startTab=search", "-apiBaseURL", "http://localhost:5001", "-marquee.appearance", "light"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["Top 10 films"].waitForExistence(timeout: 20), "needs the local server")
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
    func testDiscoverByType() {
        let app = open()
        sleep(2)
        attach(app, "search-1-all")
        app.swipeUp()
        sleep(1)
        attach(app, "search-2-all")
        app.swipeUp()
        sleep(2)
        attach(app, "search-3-all")
        app.swipeUp()
        sleep(2)
        attach(app, "search-4-all")
        for _ in 0..<4 { app.swipeDown() }
        app.buttons["Shows"].tap()
        XCTAssertTrue(app.staticTexts["Top 10 shows"].waitForExistence(timeout: 10))
        sleep(2)
        attach(app, "search-5-shows")
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertFalse(app.staticTexts["In cinemas"].exists)
        XCTAssertFalse(app.buttons["Under 95 minutes"].exists)
        XCTAssertTrue(app.buttons["One season only"].exists)
        attach(app, "search-6-shows")
    }

    /// New words bring a new list: the first tap must open what's showing, not what was there before.
    @MainActor
    func testTheFirstTapAfterNewWordsOpensTheRightTitle() {
        let app = open()
        let field = app.textFields["Films, shows and people"]
        field.tap()
        field.typeText("grey")
        XCTAssertTrue(card(app, "Grey").waitForExistence(timeout: 10))
        sleep(1)
        attach(app, "search-7-results")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "inception")
        let inception = card(app, "Inception, Film, 2010")
        XCTAssertTrue(inception.waitForExistence(timeout: 10))
        inception.tap()
        XCTAssertTrue(app.staticTexts["Christopher Nolan"].waitForExistence(timeout: 15) || app.staticTexts["Inception"].exists)
        XCTAssertFalse(app.staticTexts["Ellen Pompeo"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(inception.waitForExistence(timeout: 5), "back to the same results")

        app.buttons["Clear"].firstMatch.tap()
        field.typeText("qqzzxxw")
        XCTAssertTrue(app.staticTexts["Nothing called that. Check the spelling, or try one word."].waitForExistence(timeout: 10))
        attach(app, "search-8-nothing")
        app.buttons["Clear"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Recent searches"].waitForExistence(timeout: 5))
        attach(app, "search-9-recent")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Recently viewed"].waitForExistence(timeout: 5))
        attach(app, "search-10-viewed")
        app.buttons["Clear recently viewed"].tap()
        XCTAssertTrue(app.staticTexts["Recently viewed"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testBrowseACollectionAndFilter() {
        let app = open()
        for _ in 0..<5 where !app.buttons["Rainy night"].isHittable { app.swipeUp() }
        app.buttons["Rainy night"].tap()
        XCTAssertTrue(app.staticTexts["Rainy night"].waitForExistence(timeout: 5))
        sleep(3)
        attach(app, "browse-1-collection")
        app.buttons["Filters"].tap()
        app.buttons["Netflix"].tap()
        let show = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' AND label ENDSWITH 'films'")).firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "the button counts what you'd get")
        attach(app, "browse-2-filters")
        show.tap()
        XCTAssertTrue(app.buttons["Filters, 1"].waitForExistence(timeout: 5))
        sleep(2)
        attach(app, "browse-3-filtered")
    }

    @MainActor
    func testBrowseEverythingAndOffline() {
        let app = open()
        let browse = app.buttons["Browse everything"]
        for _ in 0..<6 where !browse.isHittable { app.swipeUp() }
        attach(app, "browse-4-way-in")
        browse.tap()
        app.buttons["Shows"].tap()
        app.buttons["Animation"].tap()
        app.buttons["Popular"].swipeLeft(velocity: .slow)
        app.buttons["Best rated"].tap()
        sleep(3)
        attach(app, "browse-5-shows")
        for _ in 0..<3 { app.swipeUp(velocity: .fast) }
        sleep(1)
        attach(app, "browse-6-deep")
        app.terminate()

        // No server: discovery comes from the phone, and a new search says so.
        let offline = XCUIApplication()
        offline.launchArguments = ["-uiTesting", "-startTab=search", "-apiBaseURL", "http://localhost:9", "-marquee.appearance", "light"]
        offline.launch()
        XCTAssertTrue(offline.staticTexts["Top 10 films"].waitForExistence(timeout: 10))
        attach(offline, "search-11-offline")
        let field = offline.textFields["Films, shows and people"]
        field.tap()
        field.typeText("incep")
        XCTAssertTrue(offline.staticTexts["Only your library for now. The rest didn't load."].waitForExistence(timeout: 10))
        attach(offline, "search-12-offline")
        offline.buttons["Clear"].firstMatch.tap()
        field.typeText("zodiac")
        XCTAssertTrue(offline.buttons["Try again"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func card(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }
}
