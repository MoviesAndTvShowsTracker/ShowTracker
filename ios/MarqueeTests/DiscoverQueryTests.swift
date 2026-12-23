import XCTest
@testable import Marquee

final class DiscoverQueryTests: XCTestCase {
    private func requests(_ shelf: DiscoverShelf, _ type: LibraryType, services: Set<Int> = [], now: Date = .now, calendar: Calendar = .current) -> [DiscoverRequest] {
        shelf.requests(type: type, region: "CA", services: services, now: now, calendar: calendar)
    }

    func testUnder95MinutesIsShortAndWellSupported() {
        let params = FilmCollection.under95.params(type: .all, region: "CA")
        XCTAssertEqual(params["with_runtime.lte"], "95")
        XCTAssertGreaterThanOrEqual(Int(params["vote_count.gte"] ?? "") ?? 0, 1000)
    }

    func testOneSeasonIsForShowsAndUnder95IsForFilms() {
        XCTAssertFalse(FilmCollection.shown(for: .films).contains(.oneSeason))
        XCTAssertFalse(FilmCollection.shown(for: .shows).contains(.under95))
        XCTAssertEqual(FilmCollection.shown(for: .all), FilmCollection.allCases)
        XCTAssertEqual(FilmCollection.oneSeason.kind(for: .all), .tv)
        XCTAssertEqual(FilmCollection.hiddenGems.kind(for: .shows), .tv)
    }

    func testHiddenGemsSkipsWhatJustCameOut() {
        let halfAYearAgo = HomeFeedLogic.key(Calendar.current.date(byAdding: .day, value: -170, to: .now)!, .current)
        XCTAssertLessThan(FilmCollection.hiddenGems.params(type: .films, region: "CA")["primary_release_date.lte"] ?? "9", halfAYearAgo)
        XCTAssertLessThan(FilmCollection.hiddenGems.params(type: .shows, region: "CA")["first_air_date.lte"] ?? "9", halfAYearAgo)
    }

    func testShelvesThatDontFitTheTypeAreLeftOut() {
        XCTAssertFalse(DiscoverShelf.shown(for: .shows).contains(.inCinemas))
        XCTAssertFalse(DiscoverShelf.shown(for: .films).contains(.newShows))
        XCTAssertEqual(DiscoverShelf.shown(for: .all), DiscoverShelf.allCases)
    }

    func testComingThisWeekUsesThePhonesOwnDates() {
        // 23 December 03:00 in London is still the 22nd in Vancouver.
        let now = ISO8601DateFormatter().date(from: "2026-12-23T03:00:00Z")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Vancouver")!
        let films = requests(.comingThisWeek, .films, now: now, calendar: calendar)[0].params
        XCTAssertEqual(films["release_date.gte"], "2026-12-23")
        XCTAssertEqual(films["release_date.lte"], "2026-12-29")
        let shows = requests(.comingThisWeek, .shows, now: now, calendar: calendar)[0].params
        XCTAssertEqual(shows["first_air_date.gte"], "2026-12-23")
        XCTAssertEqual(shows["first_air_date.lte"], "2026-12-29")
    }

    func testServicesAskForEveryNameAServiceGoesBy() {
        let both = requests(.services, .all, services: [StreamingProviderOption.max.rawValue])
        XCTAssertEqual(both.map(\.kind), [.movie, .tv])
        XCTAssertEqual(both[0].params["with_watch_providers"], "1825|1899|31")
        XCTAssertEqual(both[0].params["watch_region"], "CA")
        XCTAssertTrue(requests(.services, .all).isEmpty)
    }

    func testTwoListsTakeTurnsWithoutRepeats() {
        XCTAssertEqual(DiscoverShelf.takeTurns([[1, 2, 3], [9, 1]]), [1, 9, 2, 3])
    }

    func testTheFeatureIsTheFirstOneNotSeenWithAPicture() {
        func item(_ id: Int, picture: String? = "/p.jpg") -> MediaItem {
            MediaItem(id: id, title: "\(id)", name: nil, overview: nil, poster_path: nil, backdrop_path: picture, release_date: nil,
                      first_air_date: nil, vote_average: nil, media_type: "movie", genre_ids: nil)
        }
        let items = [item(1), item(2, picture: nil), item(3)]
        XCTAssertEqual(DiscoverShelf.feature(items) { $0.id == 1 }?.id, 3)
        XCTAssertEqual(DiscoverShelf.feature(items) { _ in true }?.id, 1)
    }
}
