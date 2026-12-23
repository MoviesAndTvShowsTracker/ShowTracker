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
        app.launchArguments = ["-startTab=\(tab)", "-apiBaseURL", "http://localhost:5003", "-marquee.appearance", env["LOOK"] == "night" ? "dark" : "light", "-home.minutes", "60"]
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
        XCTAssertFalse(app.buttons["Choose a show to invite someone"].isEnabled)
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

    /// Shows go on hold by themselves after three months. You can still ask someone to watch them with you.
    func testInvitingWithEverythingOnHold() async throws {
        try await open("home", joined: false)
        for id in ["83867", "125988", "250307", "95480", "136315", "95396"] { try await sam("/do?who=alex&path=/api/tv/tracking/stop", ["tvId": id]) }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["You"].waitForExistence(timeout: 20))
        sleep(3)
        app.tabBars.buttons["You"].tap()
        app.buttons["watching-with"].tap()
        XCTAssertTrue(app.buttons["I have a code"].waitForExistence(timeout: 10))
        sleep(1)
        shot("h1-first")
        app.buttons["I have a code"].tap()
        XCTAssertTrue(app.textFields["Code"].waitForExistence(timeout: 5))
        app.buttons["Invite someone instead"].tap()
        sleep(1)
        shot("h2-back")
        see("What will you share?")
        app.switches.matching(NSPredicate(format: "label CONTAINS 'Severance'")).firstMatch.switches.firstMatch.tap()
        app.buttons["Invite someone to 1 show"].tap()
        see("One seat saved")
    }

    func testFindingAShowToShare() async throws {
        try await open("home", joined: false)
        for id in 1...12 { try await sam("/do?who=alex&path=/api/tv/episodes/mark", ["tvId": "\(1398 + id)", "tvTitle": "Another show \(id)", "seasonNumber": 1, "episodeNumber": 1]) }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["You"].waitForExistence(timeout: 20))
        sleep(3)
        app.tabBars.buttons["You"].tap()
        app.buttons["watching-with"].tap()
        let field = app.textFields["Find a show"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        sleep(1)
        shot("h4-many")
        field.tap()
        field.typeText("sever")
        sleep(1)
        shot("h5-found")
        app.switches.matching(NSPredicate(format: "label CONTAINS 'Severance'")).firstMatch.switches.firstMatch.tap()
        app.buttons["Invite someone to 1 show"].tap()
        see("One seat saved")
    }

    /// Nothing in the diary: every button still leads somewhere.
    func testInvitingWithNoShows() async throws {
        try await open("you", joined: false)
        app.terminate()
        try await sam("/empty")
        app.launch()
        XCTAssertTrue(app.buttons["watching-with"].waitForExistence(timeout: 20))
        app.buttons["watching-with"].tap()
        XCTAssertTrue(app.buttons["Find a show"].waitForExistence(timeout: 10))
        app.buttons["I have a code"].tap()
        XCTAssertTrue(app.buttons["Invite someone instead"].waitForExistence(timeout: 5))
        app.buttons["Invite someone instead"].tap()
        XCTAssertTrue(app.buttons["Find a show"].waitForExistence(timeout: 5))
        shot("h3-none")
        app.buttons["Find a show"].tap()
        XCTAssertTrue(app.tabBars.buttons["Search"].isSelected)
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

    /// Opens a show from the page's own link.
    private func openShow(_ id: String) {
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 20))
        sleep(2)
        app.open(URL(string: "marquee://show/\(id)")!)
    }

    // MARK: Pictures to share

    private func preview(_ part: String) {
        let picture = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Preview.' AND label CONTAINS %@", part)).firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 10), "should picture: \(part)")
    }

    func testSharingAFilm() async throws {
        try await open("home", joined: true)
        try await sam("/do?who=alex&path=/api/watch/addToWatch", ["movieId": "976893", "movieTitle": "Perfect Days", "rating": 4.5])
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 20))
        sleep(2)
        app.open(URL(string: "marquee://film/976893")!)
        XCTAssertTrue(app.buttons["Watched again"].waitForExistence(timeout: 20))
        app.buttons["Share"].firstMatch.tap()
        preview("Watched on")
        sleep(3)
        shot("x1-film")
        app.buttons["Share"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Copy"].waitForExistence(timeout: 10) || app.cells["Copy"].waitForExistence(timeout: 5), "the phone's own share menu")
        sleep(1)
        shot("x2-menu")
        if app.buttons["header.closeButton"].exists { app.buttons["header.closeButton"].tap() } else { app.swipeDown(velocity: .fast) }
        sleep(1)
        app.buttons["On a photo"].tap()
        sleep(1)
        shot("x3-clear")
        app.buttons["Copy as a sticker"].tap()
        see("Copied.")
        app.buttons["Choose a photo"].tap()
        let photo = app.scrollViews.images.element(boundBy: 0)
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        sleep(2)
        photo.tap()
        XCTAssertTrue(app.buttons["Choose another photo"].waitForExistence(timeout: 15))
        sleep(1)
        shot("x4-photo")
    }

    func testFinishingASeasonOffersAPicture() async throws {
        try await open("home", joined: true)
        openShow("95480")
        see("ahead", 20)
        app.buttons["More"].tap()
        app.buttons["Mark season 1 watched"].tap()
        see("Season 1 finished")
        shot("x5-toast")
        app.buttons["Share"].firstMatch.tap()
        preview("Season 1, all 6 episodes")
        let show = app.switches["Show Sam"].firstMatch
        (show.switches.firstMatch.exists ? show.switches.firstMatch : show).tap()
        preview("Season 1 with Sam")
        sleep(2)
        shot("x6-two")
        app.buttons["Day"].tap()
        sleep(1)
        shot("x7-day")
        app.swipeDown(velocity: .fast)
        app.buttons["More"].tap()
        app.buttons["Share"].firstMatch.tap()
        preview("Season 1")
    }

    func testSharingYourStats() async throws {
        try await open("stats", joined: true)
        let share = app.buttons["Share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 20))
        share.tap()
        preview("My ")
        sleep(2)
        shot("xs-stats")
    }

    func testSharingYourFavourites() async throws {
        try await open("you", joined: true)
        for (id, title) in [("976893", "Perfect Days"), ("666277", "Past Lives"), ("655", "Paris, Texas")] {
            let film = try await sam("/do?who=alex&path=/api/tmdb/movie/\(id)")
            try await sam("/do?who=alex&path=/api/favorite/addToFavorite", ["movieId": id, "movieTitle": title, "moviePosterImage": film["poster_path"] ?? ""])
        }
        app.terminate()
        app.launch()
        let share = app.buttons["Share your favourites"]
        XCTAssertTrue(share.waitForExistence(timeout: 20))
        sleep(3)
        shot("x8-you")
        share.tap()
        preview("My favourites")
        sleep(3)
        shot("x9-favourites")
    }

    func testAShowYouShare() async throws {
        try await open("home", joined: true)
        openShow("95396")
        see("You're in step", 20)
        sleep(2)
        shot("s1-step")
        let strip = app.descendants(matching: .any)["pair-strip"]
        if env["SIZE"] != nil {
            // The strip starts below the fold.
            for step in 1...2 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
                sleep(1)
                shot("s1-large\(step)")
            }
            return
        }
        strip.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.4)).press(forDuration: 0.05, thenDragTo: strip.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.1)
        see("You've both seen it", 3)
        shot("s2-touched")
        app.buttons["we-watched"].tap()
        see("Logged for you both", 3)
        shot("s3-logged")
        app.buttons["Undo"].tap()
        sleep(2)
        let theirs = try await sam("/do?path=/api/pair")
        XCTAssertEqual((theirs["news"] as? [Any])?.count, 0, "undo took Sam's back too")
        app.buttons["episode-2-5"].tap()
        see("Was Sam there?", 5)
        sleep(1)
        shot("s4-who")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Just me'")).element(boundBy: 0).tap()
        see("You're 1 ahead", 8)
        sleep(1)
        shot("s5-ahead")
    }

    func testADoubleTapLogsOneEpisode() async throws {
        try await open("home", joined: true)
        openShow("95396")
        see("You're in step", 20)
        app.buttons["we-watched"].doubleTap()
        see("Next is episode 6", 12)
        let pair = try await sam("/do?path=/api/pair")
        XCTAssertEqual((pair["news"] as? [Any])?.count, 1)
    }

    func testAShowTheyreAheadOn() async throws {
        try await open("home", joined: true)
        openShow("136315")
        see("Sam is 2 ahead", 20)
        sleep(2)
        shot("b1-behind")
        app.buttons["I watched episode 6"].tap()
        see("Sam gave it", 5)
        shot("b2-rating")
        see("Sam is 1 ahead", 8)
        app.buttons["I watched episode 7"].tap()
        sleep(1)
        shot("b3-wave")
        see("You're in step", 8)
        sleep(1)
        shot("b4-step")
        app.swipeUp()
        sleep(1)
        shot("b5-list")
    }

    func testHomeForTwo() async throws {
        try await open("home", joined: true)
        XCTAssertTrue(app.buttons["With Sam"].waitForExistence(timeout: 20))
        app.buttons["With Sam"].tap()
        see("fit you both")
        see("Not in step yet")
        sleep(2)
        shot("h1-both")
        app.swipeUp()
        sleep(1)
        shot("h2-below")
        app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'We watched'")).firstMatch.tap()
        see("Logged for you both", 5)
        sleep(1)
        shot("h3-logged")
        app.buttons["Undo"].tap()
        sleep(1)
        app.buttons["Just me"].firstMatch.tap()
        see("Up next")
        sleep(1)
        shot("h4-me")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark'")).firstMatch.tap()
        see("Was Sam there?", 5)
        sleep(1)
        shot("h5-ask")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'We both watched'")).firstMatch.tap()
        see("Logged for you both", 5)
    }

    func testTheyLoggedOneForYouBoth() async throws {
        try await open("home", joined: true)
        XCTAssertTrue(app.buttons["With Sam"].waitForExistence(timeout: 20))
        app.buttons["With Sam"].tap()
        let logged = try await sam("/do?path=/api/pair/watched", ["tvId": "95396", "tvTitle": "Severance", "seasonNumber": 2, "episodeNumber": 5, "clientId": UUID().uuidString.lowercased()])
        XCTAssertEqual(logged["success"] as? Bool, true)
        XCUIDevice.shared.press(.home)
        app.activate()
        see("Sam logged Severance, S2 E5 for you both", 10)
        see("2 titles fit you both", 8)
        sleep(1)
        shot("n1-news")
        app.buttons["I wasn't there"].tap()
        XCTAssertTrue(app.otherElements["pair-news"].waitForNonExistence(timeout: 8))
        see("Sam is 1 ahead", 10)
        shot("n2-gone")
    }

    /// Apple's accessibility audit on each new screen. Prints what it finds; runs only when asked.
    func testAudit() async throws {
        guard env["RUN_LIVE"] == "1" else { throw XCTSkip("set TEST_RUNNER_RUN_LIVE=1") }
        func audit(_ name: String) throws {
            sleep(1)
            try app.performAccessibilityAudit { issue in
                print("AUDIT \(name): \(issue.compactDescription) | \(issue.element.map { "'\($0.label)' \($0.frame.integral)" } ?? "no element")")
                return true
            }
        }
        try await open("home", joined: true)
        XCTAssertTrue(app.buttons["With Sam"].waitForExistence(timeout: 20))
        app.buttons["With Sam"].tap()
        try audit("home")
        app.tabBars.buttons["You"].tap()
        app.buttons["watching-with"].tap()
        try audit("page")
        openShow("95396")
        see("You're in step", 20)
        try audit("show")
        app.buttons["episode-2-5"].tap()
        try audit("who")
        try await open("you", joined: false)
        XCTAssertTrue(app.buttons["watching-with"].waitForExistence(timeout: 20))
        app.buttons["watching-with"].tap()
        try audit("invite")
    }
}
