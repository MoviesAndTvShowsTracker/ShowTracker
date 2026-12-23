import XCTest
@testable import Marquee

final class AuthCheckTests: XCTestCase {
    func testATypoIsCaughtOnThePhone() {
        for good in ["a@b.co", " Ann.Lee+tv@mail.example.com "] { XCTAssertTrue(AuthCheck.looksLikeEmail(good), good) }
        for bad in ["", "ann", "ann@", "@mail.com", "ann@mail", "ann lee@mail.com", "ann@mail.", "a@@b.com"] { XCTAssertFalse(AuthCheck.looksLikeEmail(bad), bad) }
    }

    func testAnEmailAlreadyInUseIsRecognised() {
        XCTAssertTrue(AuthCheck.isTaken(APIError.server(message: "An account with that email already exists.", status: 400)))
        XCTAssertTrue(AuthCheck.isTaken(APIError.server(message: "That email is already registered.", status: 400)))
        XCTAssertFalse(AuthCheck.isTaken(APIError.server(message: "Password must be at least 6 characters.", status: 400)))
    }

    func testProblemsAreSaidPlainly() {
        XCTAssertEqual(AuthCheck.words(for: APIError.unauthorized, isNew: false), "That password doesn't match this email.")
        XCTAssertEqual(AuthCheck.words(for: APIError.server(message: "Invalid email or password", status: 401), isNew: false), "That password doesn't match this email.")
        XCTAssertEqual(AuthCheck.words(for: APIError.transport(URLError(.notConnectedToInternet)), isNew: true), "No connection. Try again when you're back online.")
        XCTAssertEqual(AuthCheck.words(for: APIError.server(message: "An account with that email already exists.", status: 400), isNew: true), "This email already has an account.")
        XCTAssertEqual(AuthCheck.words(for: APIError.server(message: "boom", status: 500), isNew: true), "Something went wrong on our side. Try again in a minute.")
    }
}
