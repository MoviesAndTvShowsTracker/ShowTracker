import XCTest
@testable import Marquee

final class ScreenStateTests: XCTestCase {
    func testDataWinsWhileRefreshing() {
        XCTAssertEqual(ScreenState.resolve(hasData: true, loading: true, waited: 9, error: nil), .ready)
    }

    func testSlowServerIsNamedAfterFourSeconds() {
        XCTAssertEqual(ScreenState.resolve(hasData: false, loading: true, waited: 3.9, error: nil), .waiting(slow: false))
        XCTAssertEqual(ScreenState.resolve(hasData: false, loading: true, waited: 4, error: nil), .waiting(slow: true))
    }

    func testFailedRefreshKeepsTheData() {
        XCTAssertEqual(
            ScreenState.resolve(hasData: true, loading: false, waited: 0, error: "boom"),
            .stale("Couldn't refresh. Pull to try again.")
        )
    }

    func testNothingToShow() {
        XCTAssertEqual(ScreenState.resolve(hasData: false, loading: false, waited: 0, error: "No signal."), .failed("No signal."))
        XCTAssertEqual(ScreenState.resolve(hasData: false, loading: false, waited: 0, error: nil), .ready)
    }

    func testOnlyAnExpiredSessionSignsYouOut() {
        XCTAssertTrue(AuthStore.endsSession(APIError.server(message: "", status: 401)))
        XCTAssertFalse(AuthStore.endsSession(URLError(.notConnectedToInternet)))
        XCTAssertFalse(AuthStore.endsSession(APIError.server(message: "", status: 503)))
    }
}
