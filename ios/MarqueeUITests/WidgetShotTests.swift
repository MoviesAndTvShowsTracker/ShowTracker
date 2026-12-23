import XCTest

/// Puts each widget on the Home Screen and photographs it. Slow, and it moves icons about, so only when asked.
@MainActor
final class WidgetShotTests: XCTestCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testWidgetsOnTheHomeScreen() throws {
        guard ProcessInfo.processInfo.environment["RUN_LIVE"] == "1" else { throw XCTSkip("needs a signed-in simulator") }
        continueAfterFailure = false
        // Home loads first, so there's something to show.
        let app = XCUIApplication()
        app.launchArguments = ["-startTab=home", "-apiBaseURL", "http://localhost:5001"]
        if ProcessInfo.processInfo.environment["KEEP"] != "1" {
            app.launch()
            Thread.sleep(forTimeInterval: 8)
        }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        // PAGES=4 adds only the fifth.
        let pages = (ProcessInfo.processInfo.environment["PAGES"] ?? "0,1,2,3,4").split(separator: ",").compactMap { Int($0) }
        for page in pages {
            openGallery()
            for _ in 0..<page { board.swipeLeft(); Thread.sleep(forTimeInterval: 0.6) }
            let add = board.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            add.tap()
            Thread.sleep(forTimeInterval: 1.2)
            if board.buttons["Done"].exists { board.buttons["Done"].tap() }
            Thread.sleep(forTimeInterval: 1.5)
        }
        shot("home")
        for look in ["Tinted", "Default"] {
            if !board.buttons[look].exists {
                startEditing()
                board.buttons["Customize"].firstMatch.tap()
            }
            XCTAssertTrue(board.buttons[look].firstMatch.waitForExistence(timeout: 5))
            board.buttons[look].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1.5)
            shot(look.lowercased())
        }
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.press(.home)
    }

    /// Needs a Streak widget on the first page.
    func testStreakOpensStats() throws {
        guard ProcessInfo.processInfo.environment["RUN_LIVE"] == "1" else { throw XCTSkip("needs a signed-in simulator") }
        XCUIApplication().terminate()
        if board.buttons["Cancel"].exists { board.buttons["Cancel"].tap() }
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.press(.home)
        let streak = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'treak'")).firstMatch
        for turn in 0..<6 where !streak.isHittable {
            shot("page\(turn)")
            board.swipeLeft()
            Thread.sleep(forTimeInterval: 1)
        }
        shot("streak")
        streak.tap()
        let app = XCUIApplication()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.navigationBars["Stats"].waitForExistence(timeout: 15))
        shot("stats")
    }

    private func startEditing() {
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 1.6)
        // On a widget the press opens its menu instead.
        let menu = board.buttons["Edit Home Screen"]
        if menu.waitForExistence(timeout: 1.5) { menu.tap() }
        let edit = board.buttons["Edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
    }

    private func openGallery() {
        startEditing()
        board.buttons["Add Widget"].firstMatch.tap()
        let search = board.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        search.typeText("Marquee")
        Thread.sleep(forTimeInterval: 1)
        let row = board.descendants(matching: .any).matching(NSPredicate(format: "label == 'Marquee' AND elementType != 1")).allElementsBoundByIndex.last { $0.isHittable }
        row?.tap()
        Thread.sleep(forTimeInterval: 1.2)
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "widget-\(name)"
        picture.lifetime = .keepAlways
        add(picture)
    }
}
