import XCTest

/// You and Stats, pressed and dragged end to end, with a picture of each part.
/// Needs the simulator signed in to an account with a few years of logs.
@MainActor
final class StatsShotTests: XCTestCase {
    private func open(_ tab: String) -> XCUIApplication {
        let env = ProcessInfo.processInfo.environment, app = XCUIApplication()
        app.launchArguments = ["-startTab=\(tab)", "-apiBaseURL", env["API"] ?? "http://localhost:5001", "-marquee.appearance", env["LOOK"] == "night" ? "dark" : "light"]
        if let size = env["SIZE"] { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launch()
        return app
    }

    private func drag(_ element: XCUIElement, from: CGFloat, to: CGFloat, y: CGFloat = 0.6, hold: TimeInterval = 0) {
        element.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y))
            .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y)), withVelocity: .default, thenHoldForDuration: hold)
    }

    func testYou() {
        let app = open("you"), title = app.staticTexts["middle-title"], ribbon = app.descendants(matching: .any)["ribbon"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        sleep(2)
        let first = title.label
        drag(ribbon, from: 0.5, to: 0.05, y: 0.8)
        sleep(1)
        let red = title.label
        XCTAssertNotEqual(red, first)
        shot("you-red")
        drag(app.buttons["middle-card"], from: 0.9, to: 0.1)
        sleep(1)
        XCTAssertNotEqual(title.label, red, "a flick turns the hand")
        app.buttons["middle-card"].tap()
        XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 5) || app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(ribbon.isHittable, "the middle card opens its page")
        app.navigationBars.buttons.firstMatch.tap()

        for part in 1...3 {
            app.swipeUp(velocity: 500)
            sleep(1)
            shot("you-\(part)")
        }
        let door = app.buttons["stats-door"]
        for _ in 0..<4 where !door.isHittable { app.swipeDown(velocity: 400) }
        door.tap()
        XCTAssertTrue(app.buttons["All time"].waitForExistence(timeout: 5))
    }

    func testTheNameOpensYourDetails() {
        let app = open("you"), name = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Watching since' OR label CONTAINS 'Add your name'")).firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 20))
        name.tap()
        XCTAssertTrue(app.navigationBars["Your details"].waitForExistence(timeout: 5))
        shot("you-details")
    }

    func testStats() {
        let app = open("stats"), big = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'hour' OR label CONTAINS ' h' OR label CONTAINS 'min'")).firstMatch
        XCTAssertTrue(app.buttons["Weekdays"].waitForExistence(timeout: 20))
        for order in ["Weekdays", "Longest", "Calendar"] {
            app.buttons[order].tap()
            XCTAssertTrue(app.buttons[order].isSelected)
            sleep(2)
            shot("stats-\(order)")
        }
        let seats = app.descendants(matching: .any)["seats"].firstMatch, resting = big.label
        seats.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.62)).tap()
        sleep(1)
        XCTAssertNotEqual(big.label, resting, "a touched seat says its night")
        shot("stats-touched")
        drag(seats, from: 0.3, to: 0.7, y: 0.6)
        sleep(1)
        XCTAssertEqual(big.label, resting, "letting go goes back to the total")
        XCTAssertTrue(app.buttons["Weekdays"].exists, "a drag on the seats never leaves the page")
        for range in ["Week", "Month", "All time"] {
            app.buttons[range].tap()
            XCTAssertTrue(app.buttons[range].isSelected)
            sleep(2)
            shot("stats-\(range.prefix(3))")
        }
        XCTAssertFalse(app.buttons["Weekdays"].exists)
    }

    func testDownTheStatsPage() {
        let app = open("stats")
        XCTAssertTrue(app.buttons["Weekdays"].waitForExistence(timeout: 20))
        let share = app.buttons["Share your stats"]
        for part in 1...16 where !share.isHittable {
            app.swipeUp(velocity: 500)
            sleep(1)
            let race = app.descendants(matching: .any)["race"].firstMatch
            if race.exists, race.isHittable {
                drag(race, from: 0.2, to: 0.85)
                XCTAssertTrue(race.exists, "a drag on the lines never leaves the page")
            }
            sleep(1)
            shot("stats-down\(part)")
        }
        XCTAssertTrue(share.isHittable)
        share.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Preview.'")).firstMatch.waitForExistence(timeout: 5))
        sleep(3)
        shot("stats-share")
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
