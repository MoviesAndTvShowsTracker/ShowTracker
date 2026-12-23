import XCTest
@testable import Marquee

final class LibraryQueryTests: XCTestCase {
    private func entry(_ title: String, _ kind: LibraryEntry.Kind = .movie, id: String? = nil, lists: Set<LibraryList> = [.watched],
                       year: Int? = nil, rating: Int? = nil, poster: String? = nil) -> LibraryEntry {
        LibraryEntry(kind: kind, id: id ?? title, title: title, posterPath: poster, year: year, rating: rating, lists: lists,
                     activityAt: nil, watched: nil, aired: nil)
    }

    private func titles(_ entries: [LibraryEntry], _ list: LibraryList = .watched, _ type: LibraryType = .all, _ sort: LibrarySort = .recent,
                        colours: [String: UInt32] = [:]) -> [String] {
        LibraryQuery.run(entries, list: list, type: type, sort: sort, colours: colours).map { $0.title }
    }

    func testTypeFiltersExceptWhereOnlyShowsLive() {
        let all = [entry("A film"), entry("A show", .tv), entry("Now", .tv, lists: [.watching])]
        XCTAssertEqual(titles(all, .watched, .films), ["A film"])
        XCTAssertEqual(titles(all, .watched, .shows), ["A show"])
        XCTAssertEqual(titles(all, .watching, .films), ["Now"])
    }

    func testAToZSkipsArticlesAndAccents() {
        let all = ["The Zoo", "Élite", "An Apple", "Elf", "A Bug's Life", "Thelma", "Elite Squad"].map { entry($0) }
        XCTAssertEqual(titles(all, .watched, .all, .title), ["An Apple", "A Bug's Life", "Elf", "Élite", "Elite Squad", "Thelma", "The Zoo"])
    }

    func testUnknownsGoLastAndEqualsKeepTheirOrder() {
        let all = [entry("none"), entry("old", year: 1995, rating: 9), entry("new", year: 2024, rating: 6), entry("old too", year: 1995, rating: 9)]
        XCTAssertEqual(titles(all, .watched, .all, .year), ["new", "old", "old too", "none"])
        XCTAssertEqual(titles(all, .watched, .all, .rating), ["old", "old too", "new", "none"])
        XCTAssertEqual(titles(all), ["none", "old", "new", "old too"])
    }

    func testColourOrderWithNoPictureLast() {
        let all = [entry("bare"), entry("blue", poster: "/b"), entry("red", poster: "/r"), entry("black", poster: "/k"), entry("unread", poster: "/u")]
        XCTAssertEqual(titles(all, .watched, .all, .colour, colours: ["/b": 0x2050C0, "/r": 0xC02020, "/k": 0x101010]),
                       ["red", "blue", "black", "bare", "unread"])
    }

    func testCountsMatchTheLists() {
        let all = [entry("1", lists: [.watched, .favourites]), entry("2", .tv, lists: [.watching, .favourites]), entry("3", lists: [.watchlist])]
        let counts = LibraryQuery.counts(all)
        for list in LibraryList.allCases { XCTAssertEqual(counts[list, default: 0], titles(all, list).count, list.rawValue) }
    }

    func testTwoThousandTitlesSortInOneFrame() {
        let all = (0..<2000).map { entry("The Título \(($0 * 7919) % 2000)", id: "\($0)", year: 1950 + $0 % 77, rating: $0 % 11, poster: "/\($0)") }
        let colours = Dictionary(uniqueKeysWithValues: (0..<2000).map { ("/\($0)", UInt32($0 * 8191) & 0xFFFFFF) })
        for sort in LibrarySort.allCases {
            let best = (0..<5).map { _ -> TimeInterval in
                let start = Date()
                _ = LibraryQuery.run(all, list: .watched, type: .all, sort: sort, colours: colours)
                return Date().timeIntervalSince(start)
            }.min()!
            XCTAssertLessThan(best, 0.016, "\(sort)")
        }
    }
}

@MainActor
final class LibraryStoreTests: XCTestCase {
    private func entry(_ id: String, _ kind: LibraryEntry.Kind, _ lists: Set<LibraryList>, rating: Int? = nil, watched: Int? = nil) -> LibraryEntry {
        LibraryEntry(kind: kind, id: id, title: "T\(id)", posterPath: nil, year: 1999, rating: rating, lists: lists, activityAt: nil, watched: watched, aired: 10)
    }

    func testAddingKeepsWhatWeKnowAndMovesToTheFront() {
        let store = LibraryStore(entries: [entry("1", .movie, [.watchlist]), entry("2", .movie, [.watchlist], rating: 8)])
        store.apply(.add(entry("2", .movie, []), to: .favourites))
        XCTAssertEqual(store.entries.map(\.id), ["2", "1"])
        XCTAssertEqual(store.entries[0].lists, [.watchlist, .favourites])
        XCTAssertEqual(store.entries[0].rating, 8)
        XCTAssertEqual(store.entries[0].year, 1999)
    }

    func testAWatchedFilmLeavesTheWatchlist() {
        let store = LibraryStore(entries: [entry("1", .movie, [.watchlist])])
        store.apply(.add(entry("1", .movie, []), to: .watched))
        XCTAssertEqual(store.entries[0].lists, [.watched])
        XCTAssertEqual(store.filmPlays, [1: 1])
        store.apply(.add(entry("1", .movie, []), to: .watched))
        XCTAssertEqual(store.filmPlays, [1: 2])
        store.apply(.remove(id: "1", kind: .movie, from: .watched))
        XCTAssertEqual(store.filmPlays, [1: 1])
        store.apply(.remove(id: "1", kind: .movie, from: .watched))
        XCTAssertTrue(store.entries.isEmpty, "in no list at all")
    }

    func testAFailedSaveGoesBack() {
        let before = [entry("1", .movie, [.watchlist]), entry("2", .tv, [.watching], watched: 3)]
        let store = LibraryStore(entries: before)
        let undo = store.apply(.progress(id: "2", watched: 4))
        XCTAssertEqual(store.entries.first { $0.id == "2" }?.watched, 4)
        store.restore(undo)
        XCTAssertEqual(store.entries, before)
    }

    func testAFilmAndAShowWithOneIdStayApart() {
        let store = LibraryStore(entries: [entry("1", .movie, [.watched]), entry("1", .tv, [.watching])])
        store.apply(.rate(id: "1", kind: .tv, rating: 4.5))
        XCTAssertEqual(store.entries.first { $0.kind == .tv }?.rating, 9)
        XCTAssertNil(store.entries.first { $0.kind == .movie }?.rating)
        store.apply(.rate(id: "1", kind: .tv, rating: 0))
        XCTAssertNil(store.entries.first { $0.kind == .tv }?.rating)
    }

    func testTrackingMovesAShowBetweenLists() {
        let store = LibraryStore(entries: [entry("5", .tv, [.watchlist, .favourites])])
        store.absorb(TrackingRecord(tvId: "5", status: "watching", tvTitle: "Silo", watchedEpisodeCount: 1, airedEpisodeCount: 10))
        XCTAssertEqual(store.entries[0].lists, [.watching, .favourites])
        store.absorb(TrackingRecord(tvId: "5", status: "completed", watchedEpisodeCount: 10, airedEpisodeCount: 10))
        XCTAssertEqual(store.entries[0].lists, [.watched, .favourites])
        XCTAssertEqual(store.entries[0].title, "T5")
        XCTAssertEqual(store.showsSeen, [5])
    }
}
