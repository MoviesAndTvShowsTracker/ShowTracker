import XCTest
@testable import Marquee

final class OutboxTests: XCTestCase {
    private final class Net: @unchecked Sendable {
        var error: Error?
        /// Only these paths fail.
        var failing: String?
        var sent: [(path: String, body: [String: Any])] = []
        var reported: [String] = []
        var saidWaiting = 0
        /// The request arrives, but its answer is lost.
        var loseReply = false
        var slow = false

        func post(_ path: String, _ data: Data) throws -> Data {
            if let error, failing == nil || failing == path { throw error }
            sent.append((path, (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]))
            if loseReply { throw Net.offline }
            return Data(#"{"success":true}"#.utf8)
        }

        static let offline = APIError.transport(URLError(.notConnectedToInternet))
    }

    private let net = Net()
    private let folder = URL.temporaryDirectory.appending(path: "outbox-\(UUID())")

    private func outbox(user: String? = "ann") -> Outbox {
        let net = net
        let box = Outbox(folder: folder, post: {
            if net.slow { try? await Task.sleep(for: .milliseconds(80)) }
            return try net.post($0, $1)
        },
                         onWaiting: { net.saidWaiting += 1 }, onLost: { net.reported.append($0) }, onSent: {})
        box.use(userId: user)
        return box
    }

    private func film(_ id: String, clientId: String = UUID().uuidString) -> OutboxItem {
        OutboxItem(path: "/watch", body: ["movieId": id, "clientId": clientId], subject: "watch:\(id)", title: "Film \(id)", kind: .log(true), dated: true)
    }

    private func unfilm(_ id: String) -> OutboxItem {
        OutboxItem(path: "/unwatch", body: ["movieId": id], subject: "watch:\(id)", title: "Film \(id)", kind: .log(false))
    }

    private func heart(_ id: String, _ on: Bool) -> OutboxItem {
        OutboxItem(path: on ? "/fav" : "/unfav", body: ["movieId": id], subject: "fav:\(id)", title: "Film \(id)", kind: .toggle(on))
    }

    func testOnlineGoesStraightOut() async throws {
        let box = outbox()
        let answer = try await box.send(film("1"))
        XCTAssertNotNil(answer)
        XCTAssertNil(net.sent[0].body["watchedAt"], "the server's clock is right when it's right now")
        let left = await box.waiting
        XCTAssertEqual(left, 0)
    }

    func testOfflineWaitsThenGoesInOrder() async throws {
        let box = outbox()
        net.error = Net.offline
        for id in ["1", "2", "3"] {
            let answer = try await box.send(film(id))
            XCTAssertNil(answer)
        }
        XCTAssertEqual(net.saidWaiting, 1, "said once per spell")
        net.error = nil
        await box.flush()
        XCTAssertEqual(net.sent.map { $0.body["movieId"] as? String }, ["1", "2", "3"])
        let left = await box.waiting
        XCTAssertEqual(left, 0)
    }

    func testItCarriesTheTimeItWasLogged() async throws {
        let box = outbox()
        net.error = Net.offline
        let before = Date.now
        _ = try await box.send(film("1"))
        try await Task.sleep(for: .milliseconds(30))
        let after = Date.now
        net.error = nil
        await box.flush()
        let at = try XCTUnwrap(ISODate.parse(net.sent[0].body["watchedAt"] as? String))
        XCTAssertGreaterThanOrEqual(at.timeIntervalSince(before), -0.01)
        XCTAssertLessThan(at, after)
    }

    func testADayYouPickedIsKept() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(OutboxItem(path: "/watch", body: ["movieId": "1", "watchedAt": "2020-01-01T20:00:00.000Z"], subject: "watch:1", title: "", kind: .log(true), dated: true))
        net.error = nil
        await box.flush()
        XCTAssertEqual(net.sent[0].body["watchedAt"] as? String, "2020-01-01T20:00:00.000Z")
    }

    func testARefusalIsReportedAndHoldsNothingUp() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        _ = try await box.send(heart("2", true))
        net.error = APIError.server(message: "no", status: 400)
        net.failing = "/watch"
        await box.flush()
        XCTAssertEqual(net.reported, ["Film 1"])
        XCTAssertEqual(net.sent.map(\.path), ["/fav"])
        do { _ = try await box.send(film("9")); XCTFail("refused at once") } catch {}
        let left = await box.waiting
        XCTAssertEqual(left, 0)
    }

    func testAServerInTroubleIsWaitedFor() async throws {
        let box = outbox()
        net.error = APIError.server(message: "", status: 503)
        _ = try await box.send(film("1"))
        await box.flush()
        let left = await box.waiting
        XCTAssertEqual(left, 1)
    }

    func testOneThatAlwaysBreaksTheServerIsKeptAndDoesntBlockTheRest() async throws {
        let box = outbox()
        net.error = APIError.server(message: "", status: 500)
        net.failing = "/watch"
        _ = try await box.send(film("1"))
        _ = try await box.send(heart("2", true))
        for _ in 0..<6 { await box.flush() }
        XCTAssertEqual(net.reported, ["Film 1"], "said once")
        XCTAssertEqual(net.sent.map(\.path), ["/fav"])
        let kept = await box.unsaved.map(\.title)
        XCTAssertEqual(kept, ["Film 1"])
        net.error = nil
        await box.retry()
        XCTAssertEqual(net.sent.map(\.path), ["/fav", "/watch"])
        let left = await box.unsaved
        XCTAssertTrue(left.isEmpty)
    }

    func testALongFaultLosesNothing() async throws {
        let box = outbox()
        net.error = APIError.server(message: "", status: 500)
        for id in 1...6 { _ = try await box.send(film("\(id)")) }
        for _ in 0..<60 { await box.flush() }
        net.error = nil
        let later = outbox()
        await later.retry()
        XCTAssertEqual(net.sent.compactMap { $0.body["movieId"] as? String }, ["1", "2", "3", "4", "5", "6"])
    }

    func testARefusedOneIsKeptUntilYouLetItGo() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        net.error = APIError.server(message: "no", status: 400)
        await box.flush()
        let kept = await box.unsaved
        XCTAssertEqual(kept.map(\.title), ["Film 1"])
        let waiting = await box.waiting
        XCTAssertEqual(waiting, 0, "it doesn't hold up reading the diary")
        await box.discard(kept[0].id)
        let left = await box.unsaved
        XCTAssertTrue(left.isEmpty)
    }

    func testAnEditNeverOvertakesALogThatIsStuck() async throws {
        let box = outbox()
        net.error = APIError.server(message: "", status: 500)
        net.failing = "/watch"
        _ = try await box.send(film("1"))
        _ = try await box.send(OutboxItem(path: "/edit", body: ["rating": 4], subject: "watch:1", title: "Film 1", kind: .set))
        for _ in 0..<8 { await box.flush() }
        XCTAssertTrue(net.sent.isEmpty)
        net.error = nil
        await box.retry()
        XCTAssertEqual(net.sent.map(\.path), ["/watch", "/edit"])
    }

    func testItIsOnThePhoneBeforeItIsSent() async throws {
        let box = outbox()
        net.slow = true
        let one = film("1")
        let send = Task { try await box.send(one) }
        try await Task.sleep(for: .milliseconds(30))
        // The app is closed now, and opened again.
        let kept = await outbox().waiting
        XCTAssertEqual(kept, 1)
        _ = try await send.value
        let left = await outbox().waiting
        XCTAssertEqual(left, 0)
        XCTAssertEqual(net.saidWaiting, 0)
    }

    func testOneFoundAfterARestartKeepsItsTime() async throws {
        net.slow = true
        let before = Date.now
        let box = outbox()
        let one = film("1")
        let send = Task { try await box.send(one) }
        try await Task.sleep(for: .milliseconds(30))
        let folder = folder, copy = URL.temporaryDirectory.appending(path: "outbox-copy-\(UUID())")
        try FileManager.default.copyItem(at: folder, to: copy)
        _ = try await send.value
        net.slow = false
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.moveItem(at: copy, to: folder)
        await outbox().flush()
        let at = try XCTUnwrap(ISODate.parse(net.sent.last?.body["watchedAt"] as? String))
        XCTAssertEqual(at.timeIntervalSince(before), 0, accuracy: 0.03)
    }

    func testTwoQuickTapsEndTheWayYouLeftThem() async throws {
        let box = outbox()
        net.slow = true
        let on = heart("1", true), off = heart("1", false)
        let first = Task { try await box.send(on) }
        try await Task.sleep(for: .milliseconds(20))
        _ = try await box.send(off)
        _ = try await first.value
        XCTAssertEqual(net.sent.map(\.path), ["/fav", "/unfav"])
    }

    func testALogMadeAsTheSessionEndsIsKept() async throws {
        let box = outbox()
        net.error = APIError.unauthorized
        _ = try await box.send(film("1"))
        let left = await box.waiting
        XCTAssertEqual(left, 1)
    }

    func testALostReplyIsSentAgainWithTheSameId() async throws {
        let box = outbox()
        net.loseReply = true
        _ = try await box.send(film("1", clientId: "abc"))
        net.loseReply = false
        await box.flush()
        XCTAssertEqual(net.sent.map { $0.body["clientId"] as? String }, ["abc", "abc"], "so the server keeps one")
    }

    func testUndoingSomethingWaitingSendsNothing() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        _ = try await box.send(film("2"))
        _ = try await box.send(unfilm("1"))
        _ = try await box.send(heart("3", true))
        _ = try await box.send(heart("3", false))
        net.error = nil
        await box.flush()
        XCTAssertEqual(net.sent.map { $0.body["movieId"] as? String }, ["2"])
    }

    func testUndoingSomethingThatMayHaveArrivedIsSentToo() async throws {
        let box = outbox()
        net.error = APIError.transport(URLError(.timedOut))
        _ = try await box.send(film("1"))
        _ = try await box.send(unfilm("1"))
        net.error = nil
        await box.flush()
        XCTAssertEqual(net.sent.map(\.path), ["/watch", "/unwatch"], "the server may have it, so it has to hear both")
    }

    func testLoggingAfterARemovalKeepsBoth() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(unfilm("1"))
        _ = try await box.send(film("1"))
        net.error = nil
        await box.flush()
        XCTAssertEqual(net.sent.map(\.path), ["/unwatch", "/watch"], "a new log isn't an undo")
    }

    func testItSurvivesARestart() async throws {
        net.error = Net.offline
        _ = try await outbox().send(film("1"))
        net.error = nil
        let later = outbox()
        await later.flush()
        XCTAssertEqual(net.sent.count, 1)
    }

    func testAnotherAccountNeverSendsThem() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        net.error = nil
        box.use(userId: "bob")
        await box.flush()
        let bobs = await box.waiting
        XCTAssertEqual(bobs, 0)
        XCTAssertTrue(net.sent.isEmpty)
        box.use(userId: nil)
        await box.flush()
        XCTAssertTrue(net.sent.isEmpty)
        box.use(userId: "ann")
        await box.flush()
        XCTAssertEqual(net.sent.count, 1)
    }

    func testSigningOutForGoodEmptiesIt() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        await box.clear()
        net.error = nil
        await outbox().flush()
        XCTAssertTrue(net.sent.isEmpty)
    }

    func testSigningOutWhileOneIsOnItsWay() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        net.error = APIError.server(message: "", status: 500)
        net.slow = true
        let flush = Task { await box.flush() }
        try await Task.sleep(for: .milliseconds(20))
        await box.clear()
        await flush.value
        let left = await box.waiting
        XCTAssertEqual(left, 0)
    }

    func testAnExpiredSessionKeepsThem() async throws {
        let box = outbox()
        net.error = Net.offline
        _ = try await box.send(film("1"))
        net.error = APIError.unauthorized
        await box.flush()
        let left = await box.waiting
        XCTAssertEqual(left, 1)
        XCTAssertTrue(net.reported.isEmpty)
    }
}
