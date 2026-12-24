import XCTest

/// Apple's accessibility audit on every screen. Needs a signed-in simulator and an API, so it runs only when asked:
/// TEST_RUNNER_RUN_LIVE=1, and TEST_RUNNER_LOOK=night or TEST_RUNNER_LOOK=large for the other two passes.
@MainActor
final class AccessibilityTests: XCTestCase {
    private static let screens: [(String, [String])] = [
        ("home", ["-startTab=home"]), ("library", ["-startTab=library"]), ("diary", ["-startTab=diary"]), ("search", ["-startTab=search"]),
        ("you", ["-startTab=you"]), ("stats", ["-startTab=stats"]), ("badges", ["-startTab=badges"]),
        ("show", ["-previewTVDetail=1396"]), ("film", ["-previewMovieDetail=27205"]), ("person", ["-previewPerson=525"]),
        ("logfilm", ["-previewLogSheet=film"]), ("logepisode", ["-previewLogSheet=episode"]),
        ("welcome", ["-startTab=welcome"]), ("starter", ["-startTab=starter"]), ("import", ["-startTab=import"]), ("bring", ["-startTab=bring"]), ("steps", ["-startTab=bring", "-importFrom=imdb"]), ("empty", ["-startTab=home", "-emptyDiary"]),
    ]

    func testEveryScreen() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["RUN_LIVE"] == "1" else { throw XCTSkip("needs a signed-in simulator") }
        let look = env["LOOK"] ?? "day"
        let app = XCUIApplication()
        for (name, arguments) in Self.screens where env["ONLY"].map({ $0.split(separator: ",").map(String.init).contains(name) }) ?? true {
            app.launchArguments = arguments + ["-apiBaseURL", env["API"] ?? "http://localhost:5001", "-marquee.appearance", look == "night" ? "dark" : "light"]
            if look == "large" { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
            app.launch()
            Thread.sleep(forTimeInterval: 3.5)
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = "ax\(look)-\(name)"
            picture.lifetime = .keepAlways
            add(picture)
            try app.performAccessibilityAudit { issue in
                let what = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame.integral)" } ?? "no element"
                print("AUDIT \(look) \(name): \(issue.compactDescription) | \(what)")
                return true
            }
        }
    }
}
