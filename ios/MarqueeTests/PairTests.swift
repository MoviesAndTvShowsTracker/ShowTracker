import XCTest
@testable import Marquee

@MainActor
final class PairTests: XCTestCase {
    private func at(_ season: Int, _ episode: Int) -> EpisodePointer { EpisodePointer(season: season, episode: episode) }
    private func keys(_ upTo: Int, season: Int = 1) -> [String] { upTo < 1 ? [] : (1...upTo).map { "\(season)-\($0)" } }

    private func show(_ mine: Int, _ theirs: Int, of count: Int = 9, id: String = "1") -> PairShow {
        func place(_ n: Int) -> PairPlace { PairPlace(next: n < count ? at(1, n + 1) : nil, rewatching: false, seen: keys(n)) }
        return PairShow(tvId: id, title: "Show \(id)", poster: nil, sharing: .both, mine: place(mine), theirs: place(theirs))
    }

    private func body(_ episode: Int, id: String = "1") -> MarkEpisodeBody {
        MarkEpisodeBody(tvId: id, seasonNumber: 1, episodeNumber: episode, runtimeMinutes: nil, episodeName: nil, tvTitle: nil, tvPosterImage: nil)
    }

    // MARK: What you could share

    func testYouCanShareAnyShowYouveStarted() {
        func entry(_ id: String, _ lists: Set<LibraryList>, kind: LibraryEntry.Kind = .tv, days: Double = 0) -> LibraryEntry {
            LibraryEntry(kind: kind, id: id, title: "Show \(id)", posterPath: nil, year: nil, rating: nil, lists: lists,
                         activityAt: Date(timeIntervalSince1970: 1e9 + days * 86400), watched: 1, aired: 9)
        }
        let entries = [entry("done", [.watched], days: 9), entry("held", [.paused], days: 8), entry("old", [.watching], days: 1),
                       entry("new", [.watching, .watched], days: 2), entry("later", [.watchlist]), entry("film", [.watched], kind: .movie)]
        XCTAssertEqual(PairShow.mine(entries).map(\.tvId), ["new", "old", "held", "done"])
        XCTAssertEqual(PairShow.mine([entry("held", [.paused, .favourites])]).count, 1, "nothing on the go is no reason to be stuck")
    }

    func testFindingAShowInABigLibrary() {
        let many = (1...40).map { show(0, 0, id: "\($0)") }
        XCTAssertEqual(ShowPicker.find(" ", in: many).count, 12)
        XCTAssertEqual(ShowPicker.find("show 37", in: many).map(\.tvId), ["37"])
        XCTAssertTrue(ShowPicker.find("nothing", in: many).isEmpty)
    }

    // MARK: Who's ahead

    func testWhosAhead() {
        XCTAssertEqual(show(4, 4).standing, .step(at(1, 5)))
        XCTAssertEqual(show(3, 5).standing, .ahead(2))
        XCTAssertEqual(show(5, 4).standing, .behind(1))
        XCTAssertEqual(show(9, 9).standing, .done)
        XCTAssertEqual(show(7, 9).standing, .ahead(2))
        XCTAssertEqual(show(9, 8).standing, .behind(1))
        XCTAssertEqual(show(0, 3).standing, .ahead(3))
    }

    func testNamesAndSpecialsDontMakeADifference() {
        var one = show(2, 2)
        one.mine?.next?.name = "Forks"
        one.theirs?.seen += ["0-1", "0-2"]
        XCTAssertEqual(one.standing, .step(EpisodePointer(season: 1, episode: 3, name: "Forks")))
    }

    func testCountsAcrossSeasonsAndSkipsWhatIHaveSeen() {
        var one = show(2, 9)
        one.theirs = PairPlace(next: at(2, 3), rewatching: false, seen: keys(9) + keys(2, season: 2))
        one.mine?.seen += ["1-5"]
        XCTAssertEqual(one.standing, .ahead(8))
    }

    /// One of you has heard about a new season and the other hasn't. Nobody is behind.
    func testOnlyOneKnowsWhatsNext() {
        var one = show(9, 9)
        one.theirs?.next = at(2, 1)
        XCTAssertEqual(one.standing, .done)
    }

    func testRewatchingSetsYouApart() {
        var one = show(2, 2)
        one.theirs?.rewatching = true
        XCTAssertEqual(one.standing, .apart(them: true))
        one.mine?.rewatching = true
        XCTAssertEqual(one.standing, .apart(them: false))
    }

    func testMyOwnScreenKnowsBetterThanTheServer() {
        let one = show(2, 4).seen(from: PairPlace(next: at(1, 5), rewatching: false, seen: keys(4)))
        XCTAssertEqual(one.standing, .step(at(1, 5)))
    }

    // MARK: Words

    func testWords() {
        XCTAssertEqual(PairWords.finding(.step(at(1, 5)), "Sam"), "You're in step")
        XCTAssertEqual(PairWords.finding(.ahead(2), "Sam"), "Sam is 2 ahead")
        XCTAssertEqual(PairWords.finding(.behind(1), "Sam"), "You're 1 ahead")
        XCTAssertEqual(PairWords.finding(.done, "Sam"), "You're both up to date")
        XCTAssertEqual(PairWords.finding(.apart(them: true), "Sam"), "Sam is rewatching this")
        XCTAssertEqual(PairWords.code("K7QM2X"), "K7Q M2X")
        let news = [5, 6].map { PairNews(id: "\($0)", tvId: "1", title: "Severance", season: 1, episode: $0) }
        XCTAssertEqual(PairWords.news([news[0]], "Alex"), "Alex logged Severance, S1 E5 for you both")
        XCTAssertEqual(PairWords.news(news, "Alex"), "Alex logged 2 episodes of Severance for you both")
    }

    // MARK: The store

    private func pair(_ shows: [PairShow]) -> Pair { Pair(status: .on, name: "Sam", shows: shows) }

    private func store(_ first: Pair, fails: Error? = nil, asked: @escaping (String) -> Void = { _ in }) -> PairStore {
        PairStore(pair: first, server: PairServer(
            load: { if let fails { throw fails }; return first },
            send: { path, _ in asked(path); if let fails { throw fails }; return first },
            preview: { _ in PairPreview(name: "Sam", shows: []) },
            watched: { body in asked("watched \(body.episodeNumber)"); if let fails { throw fails }; return nil },
            unwatched: { body in asked("unwatched \(body.episodeNumber)"); if let fails { throw fails }; return (true, nil) }
        ))
    }

    func testWatchingTogetherMovesThemOnAtOnce() async throws {
        let store = store(pair([show(4, 4)]))
        XCTAssertTrue(store.isInStep("1", next: at(1, 5)))
        _ = try await store.watched(body(5), then: at(1, 6))
        XCTAssertTrue(store.isInStep("1", next: at(1, 6)))
        XCTAssertFalse(store.isInStep("1", next: at(1, 5)))
        XCTAssertFalse(store.isInStep("2", next: at(1, 6)))
    }

    func testAFailedOnePutsThemBack() async {
        let store = store(pair([show(4, 4)]), fails: APIError.server(message: "Sam is on S1 E4.", status: 409))
        do {
            _ = try await store.watched(body(5), then: at(1, 6))
            XCTFail("should have failed")
        } catch {
            XCTAssertEqual(PairWords.failed(error), "Sam is on S1 E4.")
        }
        XCTAssertTrue(store.isInStep("1", next: at(1, 5)))
        XCTAssertEqual(PairWords.failed(APIError.transport(URLError(.notConnectedToInternet))), "Logging for you both needs a signal. Nothing was saved.")
    }

    func testAnOlderServerHidesIt() async {
        let store = store(Pair(), fails: APIError.server(message: "Not found", status: 404))
        await store.refresh()
        XCTAssertFalse(store.isKnown)
        let busy = self.store(pair([show(1, 1)]), fails: APIError.transport(URLError(.timedOut)))
        await busy.refresh()
        XCTAssertTrue(busy.isOn, "no signal keeps what we had")
    }

    func testOnlyShowsYouBothSaidYesToCount() {
        var asked = show(4, 4, id: "2")
        (asked.sharing, asked.mine, asked.theirs) = (.them, nil, nil)
        let store = store(pair([show(4, 4), asked]))
        XCTAssertEqual(store.shared.map(\.tvId), ["1"])
        XCTAssertEqual(store.asking.map(\.tvId), ["2"])
        XCTAssertFalse(store.isInStep("2", next: at(1, 5)))
    }

    func testReadsWhatTheServerSends() throws {
        let raw = """
        {"success":true,"status":"on","name":"Sam","news":[{"id":"a","tvId":"1","title":"Dark","season":1,"episode":2}],"shows":[
        {"tvId":"1","title":"Dark","poster":null,"sharing":"both","mine":{"next":{"season":1,"episode":3,"name":null},"rewatching":false,"seen":["1-1"]},
        "theirs":{"next":null,"rewatching":false,"seen":[],"ratings":{"1-1":9}}},{"tvId":"2","title":"Show","poster":"/x.jpg","sharing":"me"}]}
        """
        let pair = try JSONDecoder().decode(Pair.self, from: Data(raw.utf8))
        XCTAssertEqual(pair.shows[0].theirs?.ratings?["1-1"], 9)
        XCTAssertEqual(pair.shows[1].sharing, .me)
        XCTAssertEqual(try JSONDecoder().decode(Pair.self, from: Data(#"{"status":"none","shows":[],"news":[]}"#.utf8)), Pair())
        XCTAssertEqual(try JSONDecoder().decode(Pair.self, from: Data(#"{"status":"waiting","code":"K7QM2X","shows":[{"tvId":"1","title":"Dark","poster":null}],"news":[]}"#.utf8)).status, .waiting)
    }

    // MARK: Links

    func testInviteLinks() {
        XCTAssertEqual(DeepLink(url: URL(string: "marquee://with/k7qm2x")!), .with("K7QM2X"))
        XCTAssertNil(DeepLink(url: URL(string: "marquee://with/K7QM2")!))
        XCTAssertNil(DeepLink(url: URL(string: "marquee://with/K7QM20")!), "0 is never in a code")
        XCTAssertEqual(PairWords.cleanCode(" k7q-m2x "), "K7QM2X")
        let router = AppRouter()
        router.open(.with("K7QM2X"))
        XCTAssertEqual(router.invite, "K7QM2X")
        router.reset()
        XCTAssertNil(router.invite)
    }

    func testOneOfYouHasStartedTheNewSeasonAndTheOtherWasFinished() {
        let first = (1...4).map { "1-\($0)" }
        let mine = PairPlace(next: EpisodePointer(season: 2, episode: 2), seen: first + ["2-1"]), theirs = PairPlace(next: nil, seen: first)
        let show = PairShow(tvId: "1", title: "Show", poster: nil, sharing: .both, mine: mine, theirs: theirs)
        XCTAssertEqual(show.standing, .behind(1), "you're ahead, not both up to date")
        XCTAssertEqual(PairShow(tvId: "1", title: "Show", poster: nil, sharing: .both, mine: theirs, theirs: mine).standing, .ahead(1))
        let heard = PairPlace(next: EpisodePointer(season: 2, episode: 1), seen: first)
        XCTAssertEqual(PairShow(tvId: "1", title: "Show", poster: nil, sharing: .both, mine: heard, theirs: theirs).standing, .done)
    }

    func testAnUnsureAnswerIsNeverCalledUnsaved() {
        for error in [APIError.transport(URLError(.timedOut)), .server(message: "Something went wrong.", status: 500)] {
            XCTAssertEqual(PairWords.failed(error), "We couldn't check that saved. Look again in a moment.")
        }
    }
}
