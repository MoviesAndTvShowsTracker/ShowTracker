import XCTest
@testable import Marquee

final class StatsPageTests: XCTestCase {
    private func page(_ key: StatsRangeKey, _ range: String, rest: String = "") -> StatsPage {
        let json = #"{"ranges":{"\#(key.rawValue)":\#(range)}\#(rest)}"#
        return StatsPage(key, try! JSONDecoder().decode(DashboardStats.self, from: Data(json.utf8)))
    }

    private func bucket(_ key: String, _ label: String, _ mins: Int, future: Bool = false) -> String {
        #"{"key":"\#(key)","label":"\#(label)","tvMins":\#(mins),"filmMins":0,"plays":1,"future":\#(future)}"#
    }

    func testHoursReadTheWayYoudSayThem() {
        XCTAssertEqual(StatsPage.time(19080), "318 hours")
        XCTAssertEqual(StatsPage.time(282), "4.7 hours")
        XCTAssertEqual(StatsPage.time(240), "4 hours")
        XCTAssertEqual(StatsPage.time(60), "1 hour")
        XCTAssertEqual(StatsPage.time(45), "45 minutes")
        XCTAssertEqual(StatsPage.time(1), "1 minute")
        XCTAssertEqual(StatsPage.time(599), "10 hours")
        XCTAssertEqual(StatsPage.time(155520), "\(2592.formatted()) hours")
        XCTAssertEqual(StatsPage.short(2460), "41 h")
        XCTAssertEqual(StatsPage.short(40), "40 min")
    }

    func testAMonthOfDaysBecomesWeeks() {
        let days = (1...30).map { bucket(String(format: "2026-11-%02d", $0), "\($0)", 60) }.joined(separator: ",")
        let page = page(.month, #"{"start":"2026-11-01","totals":{"totalMins":1800,"episodePlays":30},"trend":{"unit":"day","buckets":[\#(days)]}}"#)
        XCTAssertEqual(page.bars.map(\.label), ["1–7", "8–14", "15–21", "22–28", "29–30"])
        XCTAssertEqual(page.bars.map(\.mins), [420, 420, 420, 420, 120])
        XCTAssertEqual(page.since, "in November")
    }

    func testTheTallestBarIsChosenFirst() {
        let page = page(.year, #"{"start":"2026-01-01","totals":{"totalMins":300,"filmPlays":3},"trend":{"unit":"month","buckets":[\#(bucket("2026-01", "Jan", 60)),\#(bucket("2026-02", "Feb", 180)),\#(bucket("2026-03", "Mar", 60))]}}"#)
        XCTAssertEqual(page.tallest, 1)
        XCTAssertEqual(page.since, "in 2026")
        XCTAssertEqual(page.bars.map(\.label), ["J", "F", "M"])
        XCTAssertEqual(page.bars.map(\.name), ["January", "February", "March"])
    }

    func testAllTimeCountsFromYourFirstYearAndKeepsTheLastSixteen() {
        let years = (1990...2026).map { bucket("\($0)", "’\($0 % 100)", 60) }.joined(separator: ",")
        let page = page(.all, #"{"totals":{"totalMins":2220,"filmPlays":3},"trend":{"unit":"year","buckets":[\#(years)]}}"#)
        XCTAssertEqual(page.since, "since 1990")
        XCTAssertEqual(page.bars.count, 16)
        XCTAssertEqual(page.bars.last?.name, "2026")
    }

    func testGenresAreWeighedByHours() {
        let page = page(.year, #"{"totals":{"totalMins":400,"tvMins":300,"filmMins":100,"filmPlays":3},"taste":{"tv":{"genreByEpisodes":[{"name":"Drama","pct":60},{"name":"Crime","pct":40}]},"films":{"genreByCount":[{"name":"Drama","pct":20},{"name":"Horror","pct":80}]}}}"#)
        XCTAssertEqual(page.genres.map(\.name), ["Drama", "Crime", "Horror"])
        XCTAssertEqual(page.genres.map(\.percent), [50, 30, 20])
    }

    func testRatingsAddFilmsAndShowsTogether() {
        let page = page(.year, #"{"totals":{"filmPlays":3}}"#, rest: #","films":{"ratingDistribution":[{"stars":4,"count":2},{"stars":5,"count":1}]},"tv":{"ratingDistribution":[{"stars":5,"count":1}]}"#)
        XCTAssertEqual(page.ratings.count, 10)
        XCTAssertEqual(page.ratings[7], 2)
        XCTAssertEqual(page.ratings[9], 2)
        XCTAssertEqual(page.average, 4.5)
    }

    func testAQuietRangeSaysSo() {
        let page = page(.week, #"{"totals":{"totalMins":0,"episodePlays":0,"filmPlays":0},"trend":{"buckets":[]}}"#)
        XCTAssertTrue(page.quiet)
        XCTAssertNil(page.average)
    }

    func testItOpensOnYearUnlessThatIsQuiet() {
        func opening(_ json: String) -> StatsRangeKey { StatsPage.opening(try! JSONDecoder().decode(DashboardStats.self, from: Data(json.utf8))) }
        XCTAssertEqual(opening(#"{"ranges":{"year":{"totals":{"filmPlays":1}}}}"#), .year)
        XCTAssertEqual(opening(#"{"ranges":{"year":{"totals":{"filmPlays":0}},"all":{"totals":{"filmPlays":9}}}}"#), .all)
    }

    func testTheShareCardTakesFiveDifferentPosters() {
        let page = page(.year, #"{"totals":{"filmPlays":9},"topShows":[{"tvId":1,"tvPosterImage":"/a.jpg"},{"tvId":2,"tvPosterImage":"/b.jpg"}],"films":[{"poster":"/low.jpg","rating":2},{"poster":"/top.jpg","rating":5},{"poster":"/top.jpg","rating":5},{"poster":"/mid.jpg","rating":4},{"poster":"/x.jpg","rating":3}]}"#)
        XCTAssertEqual(ShareCard.posterPaths(page), ["/a.jpg", "/b.jpg", "/top.jpg", "/mid.jpg", "/x.jpg"])
    }

    func testUnderThreeLogsIsNotEnoughToShow() {
        func enough(_ films: Int) -> Bool { StatsPage.enough(try! JSONDecoder().decode(DashboardStats.self, from: Data(#"{"overview":{"filmPlayCount":\#(films),"episodePlayCount":0}}"#.utf8))) }
        XCTAssertFalse(enough(2))
        XCTAssertTrue(enough(3))
    }
}
