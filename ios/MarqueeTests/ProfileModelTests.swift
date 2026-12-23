import XCTest
@testable import Marquee

final class ProfileModelTests: XCTestCase {
    private func entry(_ title: String, favourite: Bool = false, rating: Int? = nil, poster: String? = nil, lists: Set<LibraryList> = [.watched]) -> LibraryEntry {
        LibraryEntry(kind: .movie, id: title, title: title, posterPath: poster ?? "/\(title).jpg", year: nil, rating: rating,
                     lists: favourite ? lists.union([.favourites]) : lists, activityAt: nil, watched: nil, aired: nil)
    }

    private func stats(_ json: String) -> DashboardStats {
        try! JSONDecoder().decode(DashboardStats.self, from: Data(json.utf8))
    }

    private func fan(_ entries: [LibraryEntry]) -> [String] {
        ProfileModel(stats: nil, entries: entries, colours: [:]).fan.map(\.title)
    }

    func testTheFanHoldsYourFiveNewestFavourites() {
        let entries = [entry("best", rating: 10)] + (1...7).map { entry("f\($0)", favourite: true) }
        XCTAssertEqual(fan(entries), ["f1", "f2", "f3", "f4", "f5"])
    }

    func testAShortFanIsToppedUpWithYourBestRated() {
        let rated = [entry("seven", rating: 7), entry("ten", rating: 10), entry("four", rating: 4), entry("nine", rating: 9)]
        XCTAssertEqual(fan([entry("loved", favourite: true, rating: 8)] + rated), ["loved", "ten", "nine", "seven"])
        XCTAssertEqual(fan(rated), ["ten", "nine", "seven"])
        XCTAssertEqual(fan((1...4).map { entry("f\($0)", favourite: true) }), ["f1", "f2", "f3", "f4"])
        XCTAssertEqual(fan([]), [])
    }

    func testTheFanSkipsWhatHasNoPosterOrIsntSeen() {
        XCTAssertEqual(fan([entry("bare", favourite: true, poster: ""), entry("later", rating: 10, lists: [.watchlist])]), [])
    }

    func testTheRibbonRunsInColourOrder() {
        let entries = ["blue", "red", "green", "unknown"].map { entry($0, favourite: true) }
        let colours: [String: UInt32] = ["/blue.jpg": 0x2040D0, "/red.jpg": 0xD02020, "/green.jpg": 0x20A040]
        let model = ProfileModel(stats: nil, entries: entries, colours: colours)
        XCTAssertEqual(model.ribbon, [0xD02020, 0x20A040, 0x2040D0])
        XCTAssertEqual(model.ribbon, model.ribbon.sorted { PosterColour.sortKey($0) < PosterColour.sortKey($1) })
    }

    func testThisYearInHours() {
        let model = ProfileModel(stats: stats(#"{"year":{"totalMins":19080,"tvMins":13560,"filmMins":5520},"activity":{"streak":12},"library":{"finished":84}}"#), entries: [], colours: [:])
        XCTAssertEqual(model.hours, 318)
        XCTAssertEqual(model.tvShare, 0.71, accuracy: 0.005)
        XCTAssertEqual(model.streak, 12)
        XCTAssertEqual(model.finished, 84)
    }

    func testANewDiaryHasAHeadlineAndNoZeros() {
        let model = ProfileModel(stats: stats(#"{"year":{"totalMins":0},"activity":{"streak":0},"library":{"finished":0},"tasteHeadline":"You’re just getting started"}"#), entries: [], colours: [:])
        XCTAssertEqual(model.headline, "You’re just getting started")
        XCTAssertNil(model.detail)
        XCTAssertFalse(model.hasHours)
        XCTAssertTrue(model.counts.isEmpty)
        XCTAssertFalse(ProfileModel(stats: nil, entries: [], colours: [:]).headline.isEmpty)
    }

    func testTheLineUnderTheHeadlineIsCounted() {
        let finisher = ProfileModel(stats: stats(#"{"tasteHeadline":"You finish what you start","library":{"finished":8,"totalTracked":10},"overview":{"filmCount":2,"episodeCount":90}}"#), entries: [], colours: [:])
        XCTAssertEqual(finisher.detail, "You've seen 8 of your 10 shows to the end.")
        let other = ProfileModel(stats: stats(#"{"tasteHeadline":"You like a long story","overview":{"filmCount":1,"episodeCount":1200}}"#), entries: [], colours: [:])
        XCTAssertEqual(other.detail, "\(1200.formatted()) episodes and 1 film so far.")
    }
}
