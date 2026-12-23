import XCTest
@testable import Marquee

@MainActor
final class DeepLinkTests: XCTestCase {
    private func link(_ raw: String) -> DeepLink? { URL(string: raw).flatMap { DeepLink(url: $0) } }

    func testReadsMarqueeLinks() {
        XCTAssertEqual(link("marquee://show/1396"), .show(1396))
        XCTAssertEqual(link("marquee://film/27205"), .film(27205))
        XCTAssertEqual(link("marquee://home"), .home)
        XCTAssertEqual(link("marquee://library"), .library(nil))
        XCTAssertEqual(link("marquee://library/paused"), .library(.paused))
        XCTAssertEqual(link("marquee://diary"), .diary)
        XCTAssertEqual(link("marquee://search"), .search)
        XCTAssertEqual(link("marquee://you"), .you)
    }

    func testRefusesWhatItCannotOpen() {
        XCTAssertNil(link("marquee://film/abc"))
        XCTAssertNil(link("marquee://show/0"))
        XCTAssertNil(link("marquee://show"))
        XCTAssertNil(link("marquee://settings"))
        XCTAssertNil(link("https://example.com/show/1396"))
        XCTAssertNil(link("com.googleusercontent.apps.123:/oauth2redirect?code=1"))
    }

    func testEpisodeAlertOpensItsShow() {
        XCTAssertEqual(DeepLink(alert: ["tvId": 1396]), .show(1396))
        XCTAssertEqual(DeepLink(alert: ["tvId": "1396"]), .show(1396))
        XCTAssertNil(DeepLink(alert: ["aps": "hello"]))
    }

    func testTitlesOpenInLibraryAndReplaceWhatWasThere() {
        let router = AppRouter()
        router.open(.show(1))
        router.open(.film(2))
        XCTAssertEqual(router.tab, .library)
        XCTAssertEqual(router.paths[.library]?.count, 1)
    }

    func testAListOpensAtTheLibrarysFirstScreen() {
        let router = AppRouter()
        router.open(.show(1))
        router.open(.library(.paused))
        XCTAssertEqual(router.libraryList, .paused)
        XCTAssertEqual(router.paths[.library]?.isEmpty ?? true, true)
    }

    func testTappingTheTabAgainGoesBackThenUp() {
        let router = AppRouter()
        router.open(.show(1))
        router.reselect(.library)
        XCTAssertEqual(router.paths[.library]?.isEmpty, true)
        XCTAssertEqual(router.toTop[.library, default: 0], 0)
        router.reselect(.library)
        XCTAssertEqual(router.toTop[.library], 1)
        XCTAssertEqual(router.toTop[.home, default: 0], 0)
    }

    func testSigningOutForgetsWhereYouWere() {
        let router = AppRouter()
        router.open(.show(1))
        router.reset()
        XCTAssertEqual(router.tab, .home)
        XCTAssertTrue(router.paths.isEmpty)
        XCTAssertNil(router.libraryList)
    }
}
