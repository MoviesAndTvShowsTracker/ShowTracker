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
