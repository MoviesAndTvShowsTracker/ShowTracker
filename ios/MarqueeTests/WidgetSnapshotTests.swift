import XCTest
@testable import Marquee

@MainActor
final class WidgetSnapshotTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.locale = Locale(identifier: "en_US")
        return c
    }()
    /// A Tuesday.
    private var today: Date { cal.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 12))! }
    private func later(_ days: Int) -> Date { cal.date(byAdding: .day, value: days, to: today)! }

    private var folder: URL!
    private var store: WidgetSnapshotStore!
    private final class Count: @unchecked Sendable { var n = 0 }
    private let count = Count()
    private var reloads: Int { count.n }

    override func setUp() async throws {
        folder = URL.temporaryDirectory.appending(path: "widget-\(UUID())")
        store = WidgetSnapshotStore(folder: folder) { [count] in count.n += 1 }
    }

    private func feed(air: String? = nil) -> HomeFeed {
        var feed = HomeFeed()
        feed.upNext = [
            UpNextItem(track: TrackingRecord(tvId: "9", status: "watching", tvTitle: "Waiting", nextSeason: 1, nextEpisode: 2), nextAirDate: "2026-12-25"),
            UpNextItem(track: TrackingRecord(tvId: "7", status: "watching", tvTitle: "The Pitt", nextSeason: 2, nextEpisode: 3, nextEpisodeName: "9:00 A.M."), nextAirDate: air),
        ]
        feed.thisWeek = [
            AgendaEpisode(tvId: 7, title: "The Pitt", posterPath: nil, season: 2, episode: 3, episodeName: nil, airDate: "2026-11-26", kind: "airing"),
        ]
        feed.recap = WeekRecap(episodesThisWeek: 5, filmsThisWeek: 1, tvMinsThisWeek: 200, filmMinsThisWeek: 82, totalMinsThisWeek: 282, streak: 12, insight: nil)
        return feed
    }

    private func snapshot(_ feed: HomeFeed? = nil, at date: Date? = nil) -> WidgetSnapshot {
        WidgetSnapshot(feed: feed ?? self.feed(), now: date ?? today, calendar: cal)
    }

    func testRoundTrip() {
        let saved = snapshot()
        store.save(saved)
        XCTAssertEqual(store.load(), saved)
        XCTAssertEqual(saved.upNext?.title, "The Pitt", "an episode you can watch now, not one still to air")
        XCTAssertEqual(saved.upNext?.line, "S2 E3, 9:00 A.M.")
        XCTAssertEqual(saved.streak, 12)
    }

    func testOnlyARealChangeRedrawsTheWidget() {
        store.save(snapshot())
        store.save(snapshot(at: today.addingTimeInterval(600)))
        XCTAssertEqual(reloads, 1)
        var changed = feed()
        changed.recap = nil
        store.save(snapshot(changed))
        XCTAssertEqual(reloads, 2)
        store.save(snapshot(changed, at: later(1)))
        XCTAssertEqual(reloads, 3, "a new day, so the streak is known again")
    }

    func testSigningOutEmptiesTheWidget() throws {
        store.save(snapshot())
        store.savePicture(Data("x".utf8), for: 7)
        store.clear()
        XCTAssertNil(store.load())
        XCTAssertNil(store.picture(for: 7))
        XCTAssertEqual(reloads, 3)
    }

    func testOnlyOnePictureIsKept() {
        store.savePicture(Data("a".utf8), for: 7)
        store.savePicture(Data("b".utf8), for: 8)
        XCTAssertNil(store.picture(for: 7))
        XCTAssertEqual(store.picture(for: 8), Data("b".utf8))
    }

    func testTheWeekMovesOnWithoutTheApp() {
        let saved = snapshot()
        let now = saved.days(from: today, calendar: cal)
        XCTAssertEqual(now.map(\.number), [24, 25, 26, 27, 28, 29, 30])
        XCTAssertEqual(now.map(\.lands), [false, false, true, false, false, false, false])
        XCTAssertEqual(saved.next(from: today, calendar: cal), "Thursday: The Pitt, S2 E3")
        XCTAssertEqual(saved.next(from: later(1), calendar: cal), "Tomorrow: The Pitt, S2 E3")
        XCTAssertEqual(saved.next(from: later(2), calendar: cal), "Tonight: The Pitt, S2 E3")
        XCTAssertNil(saved.next(from: later(3), calendar: cal))
    }

    func testOldNumbersAreNotShownAsNew() {
        let saved = snapshot()
        XCTAssertEqual(saved.streak(on: later(1), calendar: cal), 12)
        XCTAssertEqual(saved.streak(on: later(2), calendar: cal), 0)
        XCTAssertEqual(saved.watched(on: later(5), calendar: cal)?.minutes, 282, "Sunday, same week")
        XCTAssertNil(saved.watched(on: later(6), calendar: cal), "Monday, a new one")
    }

    func testWatchedReadsPlainly() {
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 282, films: 1, episodes: 5).time, "4.7 h")
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 120, films: 1, episodes: 5).time, "2 h")
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 45, films: 0, episodes: 1).time, "45 min")
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 282, films: 1, episodes: 5).detail, "1 film, 5 episodes")
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 45, films: 0, episodes: 1).detail, "1 episode")
        XCTAssertEqual(WidgetSnapshot.Watched(minutes: 0, films: 0, episodes: 0).detail, "Nothing yet")
    }

    func testWidgetLinksOpen() {
        XCTAssertEqual(DeepLink(url: snapshot().upNext!.url), .show(7))
        XCTAssertEqual(DeepLink(url: WidgetSnapshot.statsURL), .stats)
        XCTAssertEqual(DeepLink(url: WidgetSnapshot.homeURL), .home)
    }

    func testAlertWords() {
        let one = feed().thisWeek[0]
        XCTAssertEqual(EpisodeAlertScheduler.words(for: one).title, "The Pitt")
        XCTAssertEqual(EpisodeAlertScheduler.words(for: one).body, "S2 E3 lands today.")
        var many = one
        many.dayCount = 3
        XCTAssertEqual(EpisodeAlertScheduler.words(for: many).body, "3 episodes of season 2 land today.")
    }
}
