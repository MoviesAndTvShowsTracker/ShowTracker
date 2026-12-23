import XCTest
@testable import Marquee

final class CreditPersonTests: XCTestCase {
    private func crew(_ people: [(Int, String)]) -> [CrewMember] {
        people.enumerated().map { CrewMember(id: $1.0, credit_id: "\($0)", name: "Person \($1.0)", job: $1.1) }
    }

    /// The Simpsons closed the app: more makers than there's room for, some credited twice.
    func testMoreMakersThanFit() {
        for count in 0...6 {
            let all = crew((0..<count).flatMap { [($0, "Executive Producer"), ($0, "Writer"), ($0, "Executive Producer")] })
            let found = CreditPersonRef.unique(all, jobs: ["Executive Producer"], limit: 2)
            XCTAssertEqual(found.map(\.id), Array(0..<min(2, count)))
        }
    }

    func testSomeoneWithoutANameIsLeftOut() {
        let all = [CrewMember(id: 1, credit_id: "a", name: "", job: "Creator"), CrewMember(id: 2, credit_id: "b", name: "Matt", job: "Creator")]
        XCTAssertEqual(CreditPersonRef.unique(all, jobs: ["Creator"], limit: 2).map(\.id), [2])
    }
}
