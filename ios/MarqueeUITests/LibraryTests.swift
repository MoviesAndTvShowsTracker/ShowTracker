import XCTest

/// Moves around the Library: opening a poster, coming back, sorting. Saves nothing.
final class LibraryTests: XCTestCase {
    func testOpenAndComeBack() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-apiBaseURL", "http://localhost:5001", "-startTab=library", "-library.list", "watched"]
        app.launch()
        guard app.tabBars.firstMatch.waitForExistence(timeout: 10) else { throw XCTSkip("Sign in on this simulator first.") }
        let wall = app.collectionViews["wall"]
        XCTAssertTrue(wall.cells.firstMatch.waitForExistence(timeout: 10))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sort by'")).firstMatch.tap()
        app.buttons["A to Z"].tap()
        sleep(1)
        wall.swipeUp(velocity: .slow)
        sleep(1)
        shot("lib-scrolled")
        let tile = wall.cells.element(boundBy: 4)
        let name = tile.label
        tile.tap()
        XCTAssertTrue(wall.waitForNonExistence(timeout: 5) || !wall.isHittable)
        sleep(2)
        shot("lib-opened")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        sleep(1)
        shot("lib-back")
        XCTAssertTrue(wall.isHittable)
        XCTAssertTrue(wall.cells[name].exists || wall.cells.matching(NSPredicate(format: "label == %@", name)).firstMatch.exists)
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/marquee-shots/\(name).png"))
    }
}
