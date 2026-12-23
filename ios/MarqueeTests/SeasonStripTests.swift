import XCTest
@testable import Marquee

final class SeasonStripTests: XCTestCase {
    private func model(_ counts: [Int], specials: Int = 0, watched: Set<String> = []) -> SeasonStripModel {
        var seasons = counts.enumerated().map { SeasonInfo(number: $0.offset + 1, episodeCount: $0.element) }
        if specials > 0 { seasons.insert(SeasonInfo(number: 0, episodeCount: specials), at: 0) }
        return SeasonStripModel(seasons: seasons, watchedKeys: watched)
    }

    func testSpecialsAreNeverABar() {
        XCTAssertEqual(model([10, 12], specials: 40).bars.map(\.season), [1, 2])
    }

    func testTallestIs54AndShortestAtLeast8() {
        let heights = model([1, 24, 200]).bars.map(\.height)
        XCTAssertEqual(heights.max(), 54)
        XCTAssertGreaterThanOrEqual(heights.min()!, 8)
    }

    func testFillIsTheShareWatchedAndNeverMoreThanFull() {
        let bars = model([4, 2], specials: 3, watched: ["1-1", "1-2", "0-1", "2-1", "2-2", "2-3"]).bars
        XCTAssertEqual(bars.map(\.fill), [0.5, 1])
    }

    func testStyleByNumberOfSeasons() {
        XCTAssertEqual(model([]).style, .hidden)
        XCTAssertEqual(model([8], specials: 2).style, .hidden)
        XCTAssertEqual(model([8, 8]).style, .strip)
        XCTAssertEqual(model(Array(repeating: 5, count: 70)).style, .strip)
        XCTAssertEqual(model(Array(repeating: 5, count: 71)).style, .menu)
    }

    func testPointToSeason() {
        let strip = model([5, 5, 5, 5])
        XCTAssertEqual(strip.season(at: 10, width: 400), 1)
        XCTAssertEqual(strip.season(at: 250, width: 400), 3)
        XCTAssertEqual(strip.season(at: -50, width: 400), 1)
        XCTAssertEqual(strip.season(at: 900, width: 400), 4)
    }

    func testRightToLeftMirrors() {
        let strip = model([5, 5, 5, 5])
        XCTAssertEqual(strip.season(at: 10, width: 400, rightToLeft: true), 4)
        XCTAssertEqual(strip.season(at: 900, width: 400, rightToLeft: true), 1)
    }
}
