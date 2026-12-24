import XCTest
@testable import Marquee

/// Answers every request from `handler` and counts them, so tests see real network behaviour.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data, TimeInterval))?
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _count = 0
    static var count: Int { lock.lock(); defer { lock.unlock() }; return _count }
    static func reset() { lock.lock(); _count = 0; lock.unlock() }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock(); Self._count += 1; Self.lock.unlock()
        let (status, data, delay) = Self.handler?(request) ?? (200, Data("{}".utf8), 0)
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

final class APIClientTests: XCTestCase {
    private func client() -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return APIClient(session: URLSession(configuration: config), retryDelays: [.zero, .zero])
    }

    override func setUp() {
        StubURLProtocol.reset()
        StubURLProtocol.handler = nil
    }

    func testConcurrentIdenticalGetsShareOneRequest() async throws {
        StubURLProtocol.handler = { _ in (200, Data(#"{"success":true,"message":"hi"}"#.utf8), 0.1) }
        let api = client()
        async let a: SuccessMessage = api.get("/api/home")
        async let b: SuccessMessage = api.get("/api/home")
        async let c: SuccessMessage = api.get("/api/home")
        let results = try await [a, b, c]
        XCTAssertEqual(results.map(\.message), ["hi", "hi", "hi"])
        XCTAssertEqual(StubURLProtocol.count, 1)
    }

    /// Tick two episodes quickly: Home asks after each, and the second must not get the first one's answer.
    func testAReadAfterAChangeDoesNotJoinOneFromBeforeIt() async throws {
        StubURLProtocol.handler = { request in
            request.httpMethod == "POST" ? (200, Data(#"{"success":true}"#.utf8), 0)
                : (200, Data(#"{"success":true,"message":"\#(StubURLProtocol.count)"}"#.utf8), 0.3)
        }
        let api = client()
        let before = Task { let answer: SuccessMessage = try await api.get("/api/home"); return answer.message }
        try await Task.sleep(for: .milliseconds(60))
        let _: SuccessMessage = try await api.post("/api/tv/episodes/mark", body: ["tvId": "1"])
        async let one: SuccessMessage = api.get("/api/home")
        async let two: SuccessMessage = api.get("/api/home")
        let after = try await [one, two].map(\.message)
        let old = try await before.value
        XCTAssertEqual(old, "1")
        XCTAssertEqual(after, ["3", "3"], "a new request, shared by both")
        XCTAssertEqual(StubURLProtocol.count, 3)
    }

    func testGetRetriesAfter503() async throws {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.count == 1 ? (503, Data("{}".utf8), 0) : (200, Data(#"{"success":true}"#.utf8), 0)
        }
        let res: SuccessMessage = try await client().get("/api/home")
        XCTAssertEqual(res.success, true)
        XCTAssertEqual(StubURLProtocol.count, 2)
    }

    func testGetGivesUpAfterTwoRetries() async {
        StubURLProtocol.handler = { _ in (502, Data("{}".utf8), 0) }
        do {
            let _: SuccessMessage = try await client().get("/api/home")
            XCTFail("should throw")
        } catch APIError.server(_, let status) {
            XCTAssertEqual(status, 502)
        } catch {
            XCTFail("unexpected \(error)")
        }
        XCTAssertEqual(StubURLProtocol.count, 3)
    }

    func testPostIsNeverRetried() async {
        StubURLProtocol.handler = { _ in (503, Data("{}".utf8), 0) }
        do {
            let _: SuccessMessage = try await client().post("/api/tv/episodes/mark", body: ["tvId": "1"])
            XCTFail("should throw")
        } catch {}
        XCTAssertEqual(StubURLProtocol.count, 1)
    }

    func testAnAnswerForSomeoneWhoSignedOutIsDropped() async throws {
        StubURLProtocol.handler = { _ in (200, Data(#"{"success":true}"#.utf8), 0.1) }
        let api = client()
        api.use(userId: "ann")
        let load = Task { let _: SuccessMessage = try await api.get("/api/home") }
        try await Task.sleep(for: .milliseconds(30))
        api.use(userId: "bob")
        do { try await load.value; XCTFail("that was Ann's Home") } catch is CancellationError {}
        api.use(userId: "bob")
        let mine: SuccessMessage = try await api.get("/api/home")
        XCTAssertEqual(mine.success, true)
    }

    func testClearingCachedResponsesEmptiesTheHTTPCache() async throws {
        let cache = URLCache(memoryCapacity: 1_000_000, diskCapacity: 0)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = cache
        let api = APIClient(session: URLSession(configuration: config))
        let request = URLRequest(url: URL(string: "https://example.com/api/home")!)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data("{}".utf8)), for: request)
        XCTAssertNotNil(cache.cachedResponse(for: request))

        api.clearCachedResponses()

        XCTAssertNil(cache.cachedResponse(for: request), "signing out leaves no API responses behind")
    }

    func testA401ForAnOlderTokenDoesNotSignOut() async {
        final class Box: @unchecked Sendable { var token = "old"; var signedOut = 0 }
        let box = Box()
        StubURLProtocol.handler = { _ in (401, Data("{}".utf8), 0.15) }
        let api = client()
        await api.configure(tokenProvider: { box.token }, onUnauthorized: { box.signedOut += 1 })

        // The token changes (password changed) while a request made with the old one is in flight.
        async let stale: SuccessMessage = api.get("/api/home")
        try? await Task.sleep(for: .milliseconds(50))
        box.token = "new"
        _ = try? await stale
        XCTAssertEqual(box.signedOut, 0, "a stale token's 401 keeps the fresh session")

        // A 401 for the token we hold now does sign out.
        let _: SuccessMessage? = try? await api.get("/api/stats/dashboard")
        XCTAssertEqual(box.signedOut, 1)
    }

    func testRawDownloadsReturnTheBodyAsIs() async throws {
        StubURLProtocol.handler = { _ in (200, Data("\u{FEFF}Date,Type\r\n".utf8), 0) }
        let data = try await client().getData("/api/diary/export", query: [URLQueryItem(name: "format", value: "csv")])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\u{FEFF}Date,Type\r\n")
    }

    func testClientErrorsAreNotRetried() async {
        StubURLProtocol.handler = { _ in (404, Data(#"{"message":"nope"}"#.utf8), 0) }
        do {
            let _: SuccessMessage = try await client().get("/api/missing")
            XCTFail("should throw")
        } catch {}
        XCTAssertEqual(StubURLProtocol.count, 1)
    }

    /// With no way through, a page says so in seconds instead of blaming a slow server.
    func testAReadWithNoWayThroughFailsQuickly() async {
        UserDefaults.standard.set("http://localhost:9", forKey: "apiBaseURL")
        defer { UserDefaults.standard.removeObject(forKey: "apiBaseURL") }
        let start = Date()
        do {
            let _: [String: String] = try await APIClient.shared.get("/api/tmdb/offline-test", auth: false)
            XCTFail("nothing is listening")
        } catch {}
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    /// Reads can wait for a signal. A save must say so at once, or your note sits in limbo.
    func testASaveWithNoConnectionFailsStraightAway() async {
        let old = UserDefaults.standard.string(forKey: "apiBaseURL")
        UserDefaults.standard.set("http://127.0.0.1:9", forKey: "apiBaseURL")
        defer { UserDefaults.standard.set(old, forKey: "apiBaseURL") }
        let client = APIClient(session: APIClient.makeSession(), sender: APIClient.makeSession(limit: 300))
        let start = Date()
        do {
            let _: SuccessMessage = try await client.post("/api/watch/addToWatch", body: ["movieId": "1"])
            XCTFail("nothing is listening there")
        } catch {}
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    /// Several files in one go, each named as the server expects to find it.
    func testFilesAreSentWithTheirNames() async throws {
        nonisolated(unsafe) var sent = ""
        StubURLProtocol.handler = { request in
            guard let stream = request.httpBodyStream else { return (400, Data(), 0) }
            stream.open()
            defer { stream.close() }
            var body = Data(), piece = [UInt8](repeating: 0, count: 4096)
            while case let read = stream.read(&piece, maxLength: piece.count), read > 0 { body.append(contentsOf: piece[0..<read]) }
            sent = String(decoding: body, as: UTF8.self)
            return (202, Data(#"{"success":true}"#.utf8), 0)
        }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["ratings.csv", "watch\"list.csv"].map { folder.appending(path: $0) }
        for file in files { try Data("Const,Title\n".utf8).write(to: file) }
        let _: SuccessMessage = try await client().upload("/api/import", files: files, auth: false)
        XCTAssertEqual(sent.components(separatedBy: "name=\"file\"; filename=\"").count, 3)
        XCTAssertTrue(sent.contains(#"filename="ratings.csv""#) && sent.contains(#"filename="watch_list.csv""#), sent)
        XCTAssertEqual(sent.components(separatedBy: "\r\n\r\nConst,Title\n\r\n--").count, 3)
        XCTAssertTrue(sent.hasSuffix("--\r\n"))
    }
}
