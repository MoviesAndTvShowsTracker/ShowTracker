import XCTest

/// Watching with someone, end to end. Needs `node backend-server/scripts/two-people.js`: the real API on
/// invented data, where Alex holds this phone and Sam answers from here.
@MainActor
final class TogetherTests: XCTestCase {
    private let app = XCUIApplication()
    private let env = ProcessInfo.processInfo.environment

    override func setUp() async throws { continueAfterFailure = false }

    /// Starts the evening again: `joined` when they already share four shows.
    private func open(_ tab: String, joined: Bool) async throws {
        do { _ = try await sam("/reset?joined=\(joined ? 1 : 0)") } catch { throw XCTSkip("needs two-people.js running") }
        app.launchArguments = ["-startTab=\(tab)", "-apiBaseURL", "http://localhost:5003", "-marquee.appearance", env["LOOK"] == "night" ? "dark" : "light", "-home.minutes", "60", "-home.together", joined ? "1" : "0"]
        app.launchEnvironment = ["MARQUEE_DEBUG_EMAIL": "alex@example.com", "MARQUEE_DEBUG_PASSWORD": "invented-pass-1"]
        if let size = env["SIZE"] { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launch()
    }

    @discardableResult
    private func sam(_ path: String, _ body: [String: Any]? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "http://localhost:5004\(path)")!)
        if let body { (request.httpMethod, request.httpBody) = ("POST", try JSONSerialization.data(withJSONObject: body)) }
        let (data, _) = try await URLSession.shared.data(for: request)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        (picture.name, picture.lifetime) = (name, .keepAlways)
        add(picture)
    }

    private func text(_ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func see(_ part: String, _ wait: TimeInterval = 10) { XCTAssertTrue(text(part).waitForExistence(timeout: wait), "should say: \(part)") }

    func testInvitingSomeone() async throws {
        try await open("you", joined: false)
        let door = app.buttons["watching-with"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        door.tap()
        see("What will you share?")
        XCTAssertFalse(app.buttons["Choose at least one"].isEnabled)
        shot("i1-choose")
        for show in ["Severance", "The Bear"] { app.switches.matching(NSPredicate(format: "label CONTAINS %@", show)).firstMatch.switches.firstMatch.tap() }
        shot("i2-chosen")
        app.buttons["Invite someone to 2 shows"].tap()
        see("One seat saved")
        sleep(1)
        shot("i3-code")
        let code = app.staticTexts["pair-code"].label.components(separatedBy: "is ").last!.replacingOccurrences(of: " ", with: "")
        try await sam("/do?path=/api/pair/accept", ["code": code])
        see("You're watching with Sam", 12)
        sleep(1)
        shot("i4-joined")
        app.buttons["What fits you both"].tap()
        XCTAssertTrue(app.buttons["With Sam"].waitForExistence(timeout: 10))
    }

    func testTakingASeat() async throws {
        try await open("home", joined: false)
        XCTAssertTrue(app.staticTexts["What fits tonight?"].waitForExistence(timeout: 20))
        let sent = try await sam("/do?path=/api/pair/invite", ["tvIds": ["95396", "136315", "95480"]])
        let code = try XCTUnwrap(sent["code"] as? String)
        app.tabBars.buttons["You"].tap()
        app.buttons["watching-with"].tap()
        app.buttons["I have a code"].tap()
        let field = app.textFields["Code"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("nope")
        app.buttons["Next"].tap()
        see("isn't a full code")
        shot("a1-code")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + code.lowercased())
        app.buttons["Next"].tap()
        see("Sam saved you a seat")
        sleep(1)
        shot("a2-accept")
        app.buttons["Take the seat"].tap()
        see("You're watching with Sam")
        sleep(1)
        shot("a3-joined")
    }

    func testThePageForTheTwoOfYou() async throws {
        try await open("you", joined: true)
        XCTAssertTrue(app.buttons["watching-with"].waitForExistence(timeout: 20))
        see("4 shows together")
        shot("p1-you")
        try await sam("/do?path=/api/pair/share", ["tvId": "125988", "on": true])
        app.buttons["watching-with"].tap()
        see("You and Sam")
        see("Sam wants to share this")
        shot("p2-page")
        app.swipeUp()
        sleep(1)
        shot("p3-page")
        app.buttons["Stop watching with Sam"].tap()
        XCTAssertTrue(app.alerts.buttons["Stop sharing"].waitForExistence(timeout: 5))
        shot("p4-stop")
        app.alerts.buttons["Stop sharing"].tap()
        see("Watch with someone")
    }
}
