import XCTest
@testable import Marquee

final class ResponseCacheTests: XCTestCase {
    override func setUp() {
        ResponseCache.use(userId: "test-a")
        ResponseCache.clearAll()
    }

    override func tearDown() {
        for id in ["test-a", "test-b"] {
            ResponseCache.use(userId: id)
            ResponseCache.clearAll()
        }
        ResponseCache.use(userId: nil)
    }

    func testRoundTrip() {
        ResponseCache.store(["one", "two"], key: "list/with odd:name")
        XCTAssertEqual(ResponseCache.load([String].self, key: "list/with odd:name"), ["one", "two"])
        ResponseCache.clear("list/with odd:name")
        XCTAssertNil(ResponseCache.load([String].self, key: "list/with odd:name"))
    }

    func testExpiredReturnsNil() {
        ResponseCache.store([1], key: "k")
        XCTAssertNil(ResponseCache.load([Int].self, key: "k", maxAge: -1))
        XCTAssertEqual(ResponseCache.load([Int].self, key: "k", maxAge: 60), [1])
    }

    func testClearAllRemovesFiles() throws {
        ResponseCache.store([1], key: "k")
        XCTAssertNotNil(ResponseCache.load([Int].self, key: "k"))
        ResponseCache.clearAll()
        XCTAssertNil(ResponseCache.load([Int].self, key: "k"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: ResponseCache.fileURL(for: "k").path))
    }

    func testOneAccountNeverSeesAnothers() {
        ResponseCache.store(["mine"], key: "k")
        ResponseCache.use(userId: "test-b")
        XCTAssertNil(ResponseCache.load([String].self, key: "k"))
    }

    func testCorruptFileReturnsNilAndIsDeleted() throws {
        ResponseCache.store([1], key: "k")
        XCTAssertNotNil(ResponseCache.load([Int].self, key: "k"))
        let file = ResponseCache.fileURL(for: "k")
        try Data("not json".utf8).write(to: file)
        XCTAssertNil(ResponseCache.load([Int].self, key: "k"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testOldDefaultsEntriesAreRemoved() {
        UserDefaults.standard.set(Data([1]), forKey: "marquee.cache.home")
        UserDefaults.standard.set(1.0, forKey: "marquee.cache.stamp.home")
        ResponseCache.removeOldEntries()
        XCTAssertNil(UserDefaults.standard.object(forKey: "marquee.cache.home"))
        XCTAssertNil(UserDefaults.standard.object(forKey: "marquee.cache.stamp.home"))
    }
}
