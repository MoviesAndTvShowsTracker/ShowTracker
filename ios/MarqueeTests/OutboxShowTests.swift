import XCTest
@testable import Marquee

/// The same words on both sides, or an undo without a signal would be sent as a deletion.
final class OutboxShowTests: XCTestCase {
    func testMarkingAndUnmarkingAreAboutTheSameThing() {
        let refs = [EpisodeRef(seasonNumber: 1, episodeNumber: 2), EpisodeRef(seasonNumber: 1, episodeNumber: 3)]
        var mark = BatchEpisodesBody(tvId: "9", episodes: refs)
        mark.nextSeason = 1
        XCTAssertEqual(mark.subject, BatchEpisodesBody(tvId: "9", episodes: refs).subject)
        XCTAssertNotEqual(mark.subject, BatchEpisodesBody(tvId: "9", episodes: [refs[0]]).subject)
        let one = MarkEpisodeBody(tvId: "9", seasonNumber: 1, episodeNumber: 2, runtimeMinutes: nil, episodeName: nil, tvTitle: nil, tvPosterImage: nil)
        XCTAssertEqual(one.subject, BatchEpisodesBody(tvId: "9", episodes: [refs[0]]).subject)
    }

    func testWatchedBeforeMarqueeIsNeverGivenADay() throws {
        let past = OutboxItem(path: "", body: BatchEpisodesBody(tvId: "9", episodes: [], undated: true), subject: "", title: nil, kind: .log(true), dated: true)
        XCTAssertFalse(String(decoding: past.stamped.body, as: UTF8.self).contains("watchedAt"))
    }
}
