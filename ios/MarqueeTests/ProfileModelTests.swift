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

    private func hand(_ entries: [LibraryEntry], _ colours: [String: UInt32] = [:]) -> [String] {
        ProfileModel(stats: nil, entries: entries, colours: colours).hand.map(\.entry.title)
    }

    func testTheHandHoldsYourFavouritesThenYourBestRated() {
        let rated = [entry("seven", rating: 7), entry("ten", rating: 10), entry("four", rating: 4), entry("nine", rating: 9)]
        XCTAssertEqual(hand([entry("loved", favourite: true, rating: 8)] + rated), ["loved", "ten", "nine", "seven"])
        XCTAssertEqual(hand((1...60).map { entry("f\($0)", favourite: true) }).count, 44)
        XCTAssertEqual(hand([]), [])
    }

    func testTheHandSkipsWhatHasNoPosterOrIsntSeen() {
        XCTAssertEqual(hand([entry("bare", favourite: true, poster: ""), entry("later", rating: 10, lists: [.watchlist])]), [])
    }

    func testTheHandRunsInColourOrderWithUnknownsLast() {
        let entries = ["blue", "unknown", "red", "green"].map { entry($0, favourite: true) }
        let colours: [String: UInt32] = ["/blue.jpg": 0x2040D0, "/red.jpg": 0xD02020, "/green.jpg": 0x20A040]
        XCTAssertEqual(hand(entries, colours), ["red", "green", "blue", "unknown"])
        let model = ProfileModel(stats: nil, entries: entries, colours: colours)
        XCTAssertEqual(model.hand.map(\.colour), [0xD02020, 0x20A040, 0x2040D0, nil])
        XCTAssertEqual(model.newest, "movieblue")
    }

    func testThisYearInHours() {
        let model = ProfileModel(stats: stats(#"{"year":{"totalMins":19080},"overview":{"totalMins":99999}}"#), entries: [], colours: [:])
        XCTAssertEqual(model.door, "318 hours in the house this year")
        XCTAssertEqual(ProfileModel(stats: stats(#"{"year":{"totalMins":70}}"#), entries: [], colours: [:]).door, "1 hour in the house this year")
        XCTAssertEqual(ProfileModel(stats: stats(#"{"year":{"totalMins":0},"overview":{"totalMins":6000}}"#), entries: [], colours: [:]).door, "100 hours in the house so far")
    }

    func testYourName() {
        func name(_ first: String?, _ last: String?) -> String? {
            ProfileModel.name(UserProfile(_id: .string("1"), firstName: first, lastName: last), nil)
        }
        XCTAssertEqual(name("Alex", "Morgan"), "Alex Morgan")
        XCTAssertEqual(name(" Alex ", ""), "Alex")
        XCTAssertNil(name("", nil))
        XCTAssertEqual(ProfileModel.name(nil, AuthSession(token: "", userId: "", email: "", firstName: "Alex")), "Alex")
    }

    func testWatchingSinceYourFirstLog() {
        XCTAssertEqual(ProfileModel(stats: stats(#"{"house":{"months":{"start":"2017-03","mins":[1]}}}"#), entries: [], colours: [:]).since, 2017)
        XCTAssertNil(ProfileModel(stats: stats("{}"), entries: [], colours: [:]).since)
    }

    func testANewDiaryHasAHeadlineAndNoZeros() {
        let model = ProfileModel(stats: stats(#"{"year":{"totalMins":0},"tasteHeadline":"You’re just getting started"}"#), entries: [], colours: [:])
        XCTAssertEqual(model.headline, "You’re just getting started")
        XCTAssertNil(model.detail)
        XCTAssertNil(model.door)
        XCTAssertFalse(ProfileModel(stats: nil, entries: [], colours: [:]).headline.isEmpty)
    }

    func testTheLineUnderTheHeadlineIsCounted() {
        let finisher = ProfileModel(stats: stats(#"{"tasteHeadline":"You finish what you start","library":{"finished":8,"totalTracked":10},"overview":{"filmCount":2,"episodeCount":90}}"#), entries: [], colours: [:])
        XCTAssertEqual(finisher.detail, "You've seen 8 of your 10 shows to the end.")
        let other = ProfileModel(stats: stats(#"{"tasteHeadline":"You like a long story","overview":{"filmCount":1,"episodeCount":1200}}"#), entries: [], colours: [:])
        XCTAssertEqual(other.detail, "\(1200.formatted()) episodes and 1 film so far.")
    }
}
