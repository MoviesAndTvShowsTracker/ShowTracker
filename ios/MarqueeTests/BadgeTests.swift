import XCTest
@testable import Marquee

final class BadgeTests: XCTestCase {
    private func badges(_ json: String) -> [DiaryBadge] {
        BadgeCatalog.badges(from: try! JSONDecoder().decode(DashboardStats.self, from: Data(json.utf8)))
    }

    func testTheSameNineteenBadges() {
        let targets = Dictionary(uniqueKeysWithValues: BadgeCatalog.badges(from: nil).map { ($0.id, $0.target) })
        XCTAssertEqual(targets, [
            "ep-1": 1, "ep-100": 100, "ep-500": 500, "ep-1000": 1000, "finish-1": 1, "finish-10": 10, "tv-24h": 1440, "tv-100h": 6000,
            "show-critic": 5, "film-1": 1, "film-25": 25, "film-50": 50, "film-100": 100, "film-24h": 1440, "film-100h": 6000,
            "critic": 10, "streak-7": 7, "streak-30": 30, "binge": 5,
        ])
    }

    func testProgressStaysBetweenEmptyAndFull() {
        let all = badges(#"{"overview":{"episodeCount":5000,"filmCount":-3,"tvMins":90000}}"#)
        XCTAssertTrue(all.allSatisfy { (0...1).contains($0.progress) })
        XCTAssertEqual(all.first { $0.id == "ep-1000" }?.progress, 1)
    }

    func testTheNextBadgeIsTheClosestUnfinishedOne() {
        let all = badges(#"{"overview":{"episodeCount":90,"filmCount":10},"activity":{"longestStreak":3}}"#)
        XCTAssertEqual(BadgeCatalog.next(all)?.id, "ep-100")
        XCTAssertNil(BadgeCatalog.next(BadgeCatalog.badges(from: nil)), "nothing started is nothing close")
    }

    func testWhatIsLeftIsSaidPlainly() {
        let all = badges(#"{"overview":{"episodeCount":99,"filmCount":21,"tvMins":1380},"activity":{"longestStreak":21}}"#)
        func left(_ id: String) -> String? { all.first { $0.id == id }?.left }
        XCTAssertEqual(left("ep-100"), "99 of 100 episodes. 1 to go.")
        XCTAssertEqual(left("streak-30"), "21 of 30 days. 9 to go.")
        XCTAssertEqual(left("tv-24h"), "23 of 24 hours. 1 to go.")
    }

    func testHowFarTheNextBadgeIs() {
        let all = badges(#"{"overview":{"episodeCount":99,"filmCount":21,"tvMins":1380},"activity":{"longestStreak":21},"funFacts":{"biggestBinge":{"count":3}}}"#)
        func away(_ id: String) -> String? { all.first { $0.id == id }?.away }
        XCTAssertEqual(away("ep-100"), "1 episode from your next badge")
        XCTAssertEqual(away("streak-30"), "9 days from your next badge")
        XCTAssertEqual(away("tv-24h"), "1 hour from your next badge")
        XCTAssertEqual(away("binge"), "2 titles from your next badge")
    }

    func testTheNumberOnTheSeatIsShort() {
        let marks = Dictionary(uniqueKeysWithValues: BadgeCatalog.badges(from: nil).map { ($0.id, $0.mark) })
        XCTAssertEqual(marks["ep-1000"], "1k")
        XCTAssertEqual(marks["tv-100h"], "100h")
        XCTAssertEqual(marks["film-50"], "50")
    }

    func testANewBadgeLightsOnce() {
        let defaults = UserDefaults(suiteName: "badges-test")!
        defaults.removePersistentDomain(forName: "badges-test")
        let one = badges(#"{"overview":{"filmCount":1}}"#)
        XCTAssertEqual(BadgeCatalog.takeNew(one, defaults), ["film-1"])
        XCTAssertEqual(BadgeCatalog.takeNew(one, defaults), [])
        XCTAssertEqual(BadgeCatalog.takeNew(badges(#"{"overview":{"filmCount":25}}"#), defaults), ["film-25"])
    }
}

final class PersonalFilesTests: XCTestCase {
    /// The next person to sign in on this phone must not meet the last one.
    @MainActor
    func testSigningOutLeavesNothingPersonalBehind() throws {
        let defaults = UserDefaults(suiteName: "personal-test")!
        defaults.set(["dune"], forKey: "recentSearches")
        defaults.set(Data([1]), forKey: "search.recentlyViewed")
        defaults.set(["film-1"], forKey: "badges.seen")
        let kept = ProfileAvatarStore.load()
        try ProfileAvatarStore.save(UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { $0.fill(CGRect(x: 0, y: 0, width: 2, height: 2)) })
        XCTAssertNotNil(ProfileAvatarStore.load())
        AuthStore.clearPersonal(defaults)
        XCTAssertNil(ProfileAvatarStore.load())
        XCTAssertNil(defaults.object(forKey: "recentSearches"))
        XCTAssertNil(defaults.object(forKey: "search.recentlyViewed"))
        XCTAssertNil(defaults.object(forKey: "badges.seen"))
        if let kept { try ProfileAvatarStore.save(kept) }
    }

    @MainActor
    func testOldSettingsAreForgotten() {
        let defaults = UserDefaults(suiteName: "old-settings-test")!
        for key in ["marquee.blobs", "marquee.gridDensity", "marquee.heroAutoplay"] { defaults.set(true, forKey: key) }
        _ = AppPreferences(defaults: defaults)
        for key in ["marquee.blobs", "marquee.gridDensity", "marquee.heroAutoplay"] { XCTAssertNil(defaults.object(forKey: key), key) }
    }
}
