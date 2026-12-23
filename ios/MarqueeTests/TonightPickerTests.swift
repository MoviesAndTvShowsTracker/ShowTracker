import XCTest
@testable import Marquee

final class TonightPickerTests: XCTestCase {
    private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }()
    private let today = ISODate.parse("2026-12-22T20:00:00.000Z")!

    private func show(_ id: String, _ minutes: Int?, air: String? = nil, status: String = "watching", watched: Int = 4, aired: Int? = 10) -> UpNextItem {
        UpNextItem(
            track: TrackingRecord(tvId: id, status: status, tvTitle: "Show \(id)", nextSeason: 1, nextEpisode: 5, nextEpisodeName: "Forks",
                                  watchedEpisodeCount: watched, airedEpisodeCount: aired),
            nextAirDate: air, nextRuntime: minutes
        )
    }

    private func film(_ id: String, _ minutes: Int?) -> FavoriteMovieDoc {
        FavoriteMovieDoc(movieId: id, movieTitle: "Film \(id)", moviePost: nil, moviePosterImage: nil, movieImage: nil, runtime: minutes)
    }

    /// Show A 50 min (watched last night), show B 58, film C 55, film D 106, show E 24.
    private var some: [TonightCandidate] {
        [("A", 50, true), ("B", 58, true), ("C", 55, false), ("D", 106, false), ("E", 24, true)].map { id, minutes, isShow in
            TonightCandidate(id: id, title: id, detail: "", minutes: minutes, source: isShow ? .episode(show(id, minutes)) : .film(film(id, minutes)))
        }
    }

    private func result(_ minutes: Int) -> TonightResult { TonightPicker.result(minutes: minutes, from: some) }

    func testPrefersRecentShowInsideTheBand() { XCTAssertEqual(result(60).pick?.id, "A") }
    func testFallsBackToLongestThatFits() { XCTAssertEqual(result(40).pick?.id, "E") }
    func testFilmWhenNoShowIsClose() { XCTAssertEqual(result(110).pick?.id, "D") }

    func testEndOfDialHasNoLimit() {
        XCTAssertEqual(result(180).count, 5)
        XCTAssertEqual(result(180).pick?.id, "A")
        let epic = some.filter { $0.id == "D" } + [TonightCandidate(id: "F", title: "F", detail: "", minutes: 181, source: .film(film("F", 181)))]
        XCTAssertEqual(TonightPicker.result(minutes: 180, from: epic).count, 2)
        XCTAssertEqual(TonightPicker.result(minutes: 180, from: epic).pick?.id, "D")
        XCTAssertEqual(TonightPicker.result(minutes: 175, from: epic).count, 1)
    }

    func testNothingFits() {
        XCTAssertNil(result(20).pick)
        XCTAssertEqual(result(20).quickest?.id, "E")
        XCTAssertNil(TonightPicker.result(minutes: 60, from: []).quickest)
    }

    func testAlsoIsAtMostThreeWithoutThePick() {
        XCTAssertEqual(result(110).also.map(\.id), ["B", "C", "A"])
        XCTAssertEqual(result(40).also, [])
    }

    func testUnairedAndUnknownLengthsAreLeftOut() {
        var feed = HomeFeed()
        feed.upNext = [
            show("1", 50),
            show("2", 50, air: "2026-12-23"),
            show("3", nil),
            show("4", 50, air: "2026-12-22"),
            show("5", 50, watched: 10, aired: 10),
            show("6", 50, status: "rewatching"),
        ]
        feed.films = [film("7", 100), film("8", nil), film("9", 0)]
        let list = TonightPicker.candidates(feed: feed, today: today, calendar: utc)
        XCTAssertEqual(list.map(\.id), ["tv-1", "tv-4", "movie-7"])
        XCTAssertEqual(list.map(\.detail), ["S1 E5, Forks", "S1 E5, Forks", "Film, on your watchlist"])
        XCTAssertEqual(list.map(\.minutes), [50, 50, 100])
    }

    func testLabels() {
        XCTAssertEqual([55, 60, 95, 120, 180].map(TonightPicker.label),
                       ["55 minutes", "1 hour", "1 hour 35 min", "2 hours", "As long as you like"])
    }
}
