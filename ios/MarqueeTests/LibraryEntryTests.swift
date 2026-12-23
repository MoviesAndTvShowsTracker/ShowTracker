import XCTest
@testable import Marquee

final class LibraryEntryTests: XCTestCase {
    private let json = """
    {"success":true,"items":[
      {"k":"tv","id":"1396","t":"Breaking Bad","p":"/x.jpg","y":2008,"r":9,"l":["watching","favourites"],"at":"2026-12-20T20:00:00.000Z","n":16,"of":62},
      {"k":"movie","id":"1396","t":"Mirror","p":null,"y":null,"r":null,"l":["watched","somethingNew"],"at":null}
    ]}
    """

    func testDecodesShowsAndFilms() throws {
        let items = try JSONDecoder().decode(LibraryResponse.self, from: Data(json.utf8)).items
        XCTAssertEqual(items[0].kind, .tv)
        XCTAssertEqual(items[0].title, "Breaking Bad")
        XCTAssertEqual(items[0].lists, [.watching, .favourites])
        XCTAssertEqual([items[0].watched, items[0].aired], [16, 62])
        XCTAssertEqual(items[0].activityAt, ISODate.parse("2026-12-20T20:00:00.000Z"))
        XCTAssertNil(items[1].year)
        XCTAssertEqual(items[1].lists, [.watched], "a list this version doesn't know is ignored")
        XCTAssertNotEqual(items[0].key, items[1].key, "a film and a show can share an id")
    }

    func testSurvivesBeingSaved() throws {
        let items = try JSONDecoder().decode(LibraryResponse.self, from: Data(json.utf8)).items
        let again = try JSONDecoder().decode([LibraryEntry].self, from: JSONEncoder().encode(items))
        XCTAssertEqual(again, items)
    }
}
