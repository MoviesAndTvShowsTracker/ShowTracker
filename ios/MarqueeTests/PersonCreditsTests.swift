import XCTest
@testable import Marquee

final class PersonCreditsTests: XCTestCase {
    private let today = "2026-12-22"

    private func credit(_ id: Int, type: String = "movie", date: String = "2020-01-01", character: String? = nil,
                        job: String? = nil, department: String? = nil, votes: Int = 10) -> PersonCredit {
        PersonCredit(id: id, media_type: type, title: "T\(id)", name: nil, poster_path: "/p.jpg", release_date: date, first_air_date: nil,
                     character: character, job: job, department: department, vote_average: nil, vote_count: votes, adult: false,
                     credit_id: "\(id)\(job ?? "c")", episode_count: nil)
    }

    private func list(_ cast: [PersonCredit], _ crew: [PersonCredit] = [], department: String = "Acting", films: Set<Int> = [], shows: Set<Int> = []) -> PersonCreditsProcessor.Work {
        PersonCreditsProcessor.work(cast: cast, crew: crew, department: department, films: films, shows: shows, today: today)
    }

    func testActingInAndDirectingAFilmCountsOnce() {
        let work = list([credit(1, character: "Cléo"), credit(2, character: "Ana")], [credit(1, job: "Director", department: "Directing")], films: [1])
        XCTAssertEqual(work.seen, 1)
        XCTAssertEqual(work.total, 2)
        XCTAssertEqual(work.credits.count, 2)
    }

    func testAFilmAndAShowCanShareANumber() {
        let work = list([credit(1, character: "A"), credit(1, type: "tv", character: "B")], films: [1])
        XCTAssertEqual(work.total, 2)
        XCTAssertEqual(work.seen, 1)
    }

    func testTalkShowsAreLeftOut() {
        let work = list([credit(1, type: "tv", character: "Self - Guest"), credit(2, character: "Himself"), credit(3, character: "Nora")])
        XCTAssertEqual(work.credits.map(\.id), [3])
    }

    func testSeenTitlesComeFirstThenTheBestKnown() {
        let work = list([credit(1, character: "A", votes: 900), credit(2, character: "B", votes: 5), credit(3, character: "C", votes: 50)], films: [2])
        XCTAssertEqual(work.credits.map(\.id), [2, 1, 3])
    }

    func testAnythingNotOutYetIsShownLastAndNotCounted() {
        let work = list([credit(1, date: "2027-05-01", character: "A", votes: 900), credit(2, date: "", character: "B", votes: 900), credit(3, character: "C")])
        XCTAssertEqual(work.credits.map(\.id), [3, 1, 2])
        XCTAssertEqual(work.total, 1)
    }

    func testAComposersMusicCountsNotTheirCameos() {
        let work = list([credit(1, character: "Piano man")], [credit(2, job: "Original Music Composer", department: "Sound"), credit(3, job: "Thanks", department: "Crew")], department: "Sound")
        XCTAssertEqual(work.credits.map(\.id).sorted(), [1, 2])
        XCTAssertFalse(work.credits.contains { $0.id == 3 })
    }

    func testTheCardSaysItLikeAPerson() {
        XCTAssertEqual(PersonCreditsProcessor.line(seen: 4, total: 9), "You've seen 4 of the 9 films and shows here.")
        XCTAssertEqual(PersonCreditsProcessor.line(seen: 0, total: 9), "None of these yet. Pick one for tonight.")
        XCTAssertEqual(PersonCreditsProcessor.line(seen: 9, total: 9), "You've seen everything here.")
        XCTAssertEqual(PersonCreditsProcessor.line(seen: 1, total: 1), "You've seen everything here.")
    }

    func testBornLine() {
        XCTAssertEqual(PersonCreditsProcessor.about(role: "Actor", born: "1983-03-07", died: nil, place: "Los Angeles, California, USA", locale: Locale(identifier: "en_GB")),
                       "Actor, born 7 March 1983 in Los Angeles")
        XCTAssertEqual(PersonCreditsProcessor.about(role: "Director", born: "1928-05-30", died: "2019-03-29", place: nil, locale: Locale(identifier: "en_GB")),
                       "Director, 1928 to 2019")
        XCTAssertEqual(PersonCreditsProcessor.about(role: nil, born: nil, died: nil, place: "Lagos"), "")
        XCTAssertEqual(PersonCreditsProcessor.about(role: "Writer", born: nil, died: nil, place: nil), "Writer")
    }
}
