import XCTest
@testable import Marquee

/// Press and hold a poster: the same list everywhere, from what the diary knows about the title.
final class QuickActionMenuTests: XCTestCase {
    private func film(plays: Int = 0, lists: Set<LibraryList> = []) -> LibraryEntry {
        LibraryEntry(kind: .movie, id: "1", title: "Past Lives", posterPath: nil, year: nil, rating: nil,
                     lists: lists, activityAt: nil, watched: plays > 0 ? plays : nil, aired: nil)
    }

    private func show(lists: Set<LibraryList>) -> LibraryEntry {
        LibraryEntry(kind: .tv, id: "1", title: "Severance", posterPath: nil, year: nil, rating: nil,
                     lists: lists, activityAt: nil, watched: nil, aired: nil)
    }

    func testBeforeTheLibraryLoadsOnlySharingIsOffered() {
        XCTAssertEqual(QuickAction.menu(.movie, nil, loaded: false), [.share])
        XCTAssertEqual(QuickAction.menu(.tv, nil, loaded: false), [.share])
    }

    func testAFilmYouHaventSeen() {
        XCTAssertEqual(QuickAction.menu(.movie, nil, loaded: true), [.watched, .rate, .watchlist(true), .favourite(true), .share])
        XCTAssertEqual(QuickAction.menu(.movie, film(lists: [.watchlist]), loaded: true),
                       [.watched, .rate, .watchlist(false), .favourite(true), .share])
    }

    func testAFilmYouHaveSeen() {
        XCTAssertEqual(QuickAction.menu(.movie, film(plays: 2, lists: [.watched, .favourites]), loaded: true),
                       [.watchAgain, .rate, .favourite(false), .share], "seen, so it doesn't belong on the watchlist")
        XCTAssertEqual(QuickAction.menu(.movie, film(plays: 1, lists: [.watched, .watchlist]), loaded: true),
                       [.watchAgain, .rate, .watchlist(false), .favourite(true), .share], "an old one can still be cleared")
    }

    func testShowsAreLoggedByTheEpisodeSoTheirPosterDoesntOfferWatched() {
        XCTAssertEqual(QuickAction.menu(.tv, nil, loaded: true), [.watchlist(true), .favourite(true), .share])
        XCTAssertEqual(QuickAction.menu(.tv, show(lists: [.watching]), loaded: true), [.rate, .favourite(true), .share])
        XCTAssertEqual(QuickAction.menu(.tv, show(lists: [.watchlist]), loaded: true), [.watchlist(false), .favourite(true), .share])
    }

    func testAFilmThatIsntOutYetCantBeWatched() {
        XCTAssertEqual(QuickAction.menu(.movie, nil, loaded: true, released: false), [.watchlist(true), .favourite(true), .share])
    }
}
