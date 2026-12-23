import XCTest

/// Launch and scrolling numbers for docs/performance.md. Run through ios/scripts/perf.sh.
/// Only scrolls: it never logs, rates or changes anything, because on a phone it runs on a real account.
final class PerformanceTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        #if DEBUG
        app.launchArguments += ["-uiTesting"]
        #endif
        // Release builds measure the signed-in account, so the lists are as long as real ones.
    }

    func testLaunch() {
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)]) {
            app.launch()
        }
    }

    func testHomeScroll() throws { try measureScroll(tab: "Home") }

    func testLibraryScroll() throws {
        // Before the redesign the closest thing to a library was the TV tab.
        app.launch()
        try measureScroll(tab: app.tabBars.buttons["Library"].waitForExistence(timeout: 5) ? "Library" : "TV")
    }

    func testWallScrollTwelve() { measureWall(across: "12") { $0.swipeUp(velocity: .fast); $0.swipeUp(velocity: .fast); $0.swipeDown(velocity: .fast) } }

    func testWallScrollThree() { measureWall(across: "3") { $0.swipeUp(velocity: .fast); $0.swipeUp(velocity: .fast); $0.swipeDown(velocity: .fast) } }

    func testWallPinch() {
        measureWall(across: "3") {
            $0.pinch(withScale: 0.4, velocity: -2)
            $0.pinch(withScale: 2.5, velocity: 2)
        }
    }

    /// 2,000 posters in the lab screen (`-startTab=wall`). Release needs `EXTRA="SWIFT_ACTIVE_COMPILATION_CONDITIONS=PERF"`.
    private func measureWall(across: String, _ moves: (XCUIElement) -> Void) {
        app.launchArguments += ["-startTab=wall"]
        app.launch()
        let wall = app.collectionViews["wall"]
        XCTAssertTrue(wall.cells.firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        app.buttons["Across, 3"].tap()
        app.buttons[across].firstMatch.tap()
        sleep(2)
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app)], options: options) { moves(wall) }
    }

    private func measureScroll(tab: String) throws {
        app.launch()
        let button = app.tabBars.buttons[tab]
        guard button.waitForExistence(timeout: 15) else { throw XCTSkip("Sign in on this device first.") }
        button.tap()
        sleep(3)
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTHitchMetric(application: app)], options: options) {
            for _ in 0..<3 { app.swipeUp(velocity: .fast) }
            for _ in 0..<3 { app.swipeDown(velocity: .fast) }
        }
    }
}
