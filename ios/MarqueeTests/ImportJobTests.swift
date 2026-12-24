import XCTest
@testable import Marquee

final class ImportJobTests: XCTestCase {
    /// The server's `report` is an object; reading it as text made every finished import fail to load.
    func testFinishedJobDecodes() throws {
        let json = """
        {"success":true,"job":{"_id":"6","userFrom":"5","status":"completed","phase":"done",
         "progress":{"phase":"writing_movies","done":412,"total":412,"titles":205},
         "summary":{"titles":205,"minutes":73421,"earliestYear":2016,"unmatched":["Gone Show"]},
         "report":{"tv":{"mapped":120,"unmapped":[{"tvdbId":"9","name":"Gone Show"}]}},
         "createdAt":"2026-12-22T10:00:00.000Z"}}
        """
        let job = try JSONDecoder().decode(ImportStatusResponse.self, from: Data(json.utf8)).job
        XCTAssertEqual(job?.status, "completed")
        XCTAssertEqual(job?.summary, .init(titles: 205, minutes: 73421, earliestYear: 2016, unmatched: ["Gone Show"]))
        XCTAssertEqual(job?.progress?.done, 412)
    }

    func testJobFromAnOlderServerDecodes() throws {
        let json = #"{"job":{"status":"processing","phase":"mapping_tv (20/300)","source":"an app from the future"}}"#
        let job = try JSONDecoder().decode(ImportStatusResponse.self, from: Data(json.utf8)).job
        XCTAssertEqual(job?.status, "processing")
        XCTAssertNil(job?.progress)
    }
}
