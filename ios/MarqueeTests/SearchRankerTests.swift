import XCTest
@testable import Marquee

private func item(_ id: Int, _ title: String, _ type: String = "movie") -> MediaItem {
    MediaItem(id: id, title: type == "movie" ? title : nil, name: type == "movie" ? nil : title, overview: nil, poster_path: "/p.jpg",
              backdrop_path: nil, release_date: nil, first_air_date: nil, vote_average: nil, media_type: type, genre_ids: nil)
}

private func page(_ items: [MediaItem], of total: Int = 1) -> TMDBPaged<MediaItem> {
    TMDBPaged(page: 1, results: items, total_pages: total, total_results: items.count)
}

@MainActor
final class SearchRankerTests: XCTestCase {
    func testExactTitleBeatsAMorePopularPartialMatch() {
        XCTAssertEqual(SearchRanker.top([item(1, "Alien: Romulus"), item(2, "Alien")], query: "alien", library: [])?.id, 2)
    }

    func testYourLibraryWinsBetweenEqualMatches() {
        let results = [item(1, "Dark"), item(2, "Dark", "tv")]
        XCTAssertEqual(SearchRanker.top(results, query: "dark", library: ["tv2"])?.id, 2)
        XCTAssertEqual(SearchRanker.top(results, query: "dark", library: [])?.id, 1)
        // Being yours doesn't beat being right.
        XCTAssertEqual(SearchRanker.top([item(1, "Heat"), item(2, "Heathers")], query: "heat", library: ["movie2"])?.id, 1)
    }

    func testPartOfANameFindsThePerson() {
        let people = [item(1, "Teo Yoo", "person"), item(2, "Matteo Garrone", "person"), item(3, "Yoo Teo-jun", "person")]
        XCTAssertEqual(SearchRanker.people(people, query: "teo").map(\.id), [1, 3])
        XCTAssertEqual(SearchRanker.top([item(9, "Meteor")] + people, query: "teo", library: [])?.id, 1)
    }

    func testSpacesAccentsAndPunctuationAreIgnored() {
        for query in [" amelie ", "Amélie", "AMELIE"] {
            XCTAssertEqual(SearchRanker.top([item(1, "Amelie's Tale"), item(2, "Amélie")], query: query, library: [])?.id, 2)
        }
        XCTAssertEqual(SearchRanker.top([item(1, "Spiders"), item(2, "Spider-Man")], query: "spiderman", library: [])?.id, 2)
        XCTAssertEqual(SearchRanker.top([item(1, "Matrix Kids"), item(2, "The Matrix")], query: "matrix", library: [])?.id, 2)
    }

    func testATitleFoundUnderAnotherNameStillShows() {
        XCTAssertEqual(SearchRanker.top([item(1, "Money Heist", "tv")], query: "casa de papel", library: [])?.id, 1)
    }

    func testLibraryMatchesNeedNoServer() {
        let library = [LibraryEntry(kind: .tv, id: 1, title: "Grey's Anatomy", posterPath: nil), LibraryEntry(kind: .movie, id: 2, title: "Agreed", posterPath: nil)]
        XCTAssertEqual(SearchRanker.library(library, query: "g").map(\.id), [1])
        XCTAssertTrue(SearchRanker.library(library, query: " ").isEmpty)
    }

    func testAnOldSlowAnswerNeverReplacesANewerOne() async {
        let model = SearchModel(delay: .zero) { query, _ in
            // Ignores being cancelled, as a request already on its way would.
            if query == "dar" { await Task.detached { try? await Task.sleep(for: .milliseconds(150)) }.value }
            return page([item(query == "dar" ? 1 : 2, query)])
        }
        model.query = "dar"
        let slow = Task { await model.search() }
        try? await Task.sleep(for: .milliseconds(30))
        model.query = "dark"
        await model.search()
        await slow.value
        XCTAssertEqual(model.results.map(\.id), [2])
        XCTAssertFalse(model.searching)
    }

    func testAFailureKeepsTheLastAnswerOffTheNewWords() async {
        let model = SearchModel(delay: .zero) { query, _ in
            if query == "heat" { throw URLError(.notConnectedToInternet) }
            return page([item(1, query)])
        }
        model.query = "dark"
        await model.search()
        model.query = "heat"
        await model.search()
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertTrue(model.failed)
        model.query = ""
        await model.search()
        XCTAssertFalse(model.failed)
    }

    func testMorePagesAddEachTitleOnce() async {
        let model = SearchModel(delay: .zero) { _, number in page(number == 1 ? [item(1, "a"), item(1, "a", "tv")] : [item(1, "a"), item(3, "c")], of: 2) }
        model.query = "a"
        await model.search()
        await model.loadMore()
        await model.loadMore()
        XCTAssertEqual(model.results.map(\.key), ["movie1", "tv1", "movie3"])
    }

    // MARK: - Browse

    func testNewestStopsAtToday() {
        let params = BrowseQuery(kind: .movie, sort: .newest).request.params
        XCTAssertEqual(params["primary_release_date.lte"], HomeFeedLogic.key(.now, .current))
        XCTAssertEqual(BrowseQuery(kind: .tv, sort: .newest).request.path, "discover/tv")
    }

    func testBrowseCombinesItsFilters() {
        let params = BrowseQuery(kind: .tv, sort: .topRated, genreId: 80, providerIds: [8], watchRegion: "CA", years: 1990...1999).request.params
        XCTAssertEqual(params["with_genres"], "80")
        XCTAssertEqual(params["with_watch_providers"], "8")
        XCTAssertEqual(params["watch_region"], "CA")
        XCTAssertEqual(params["first_air_date.gte"], "1990-01-01")
        XCTAssertEqual(params["first_air_date.lte"], "1999-12-31")
        XCTAssertNotNil(params["vote_count.gte"])
    }

    func testACollectionKeepsItsRulesWithAService() {
        let params = BrowseQuery(kind: .movie, providerIds: [8], collection: .under95).request.params
        XCTAssertEqual(params["with_runtime.lte"], "95")
        XCTAssertEqual(params["with_watch_providers"], "8")
    }

    func testTheNextPageLoadsTwoScreensEarly() {
        XCTAssertFalse(BrowseModel.wantsMore(at: 10, of: 60))
        XCTAssertTrue(BrowseModel.wantsMore(at: 36, of: 60))
    }
}
