import XCTest
@testable import Marquee

@MainActor
final class ImportModelTests: XCTestCase {
    private final class Server: @unchecked Sendable {
        var answers: [ImportJob?] = []
        var send: Result<ImportJob?, Error> = .success(nil)
        var asked = 0
        func next() -> ImportJob? {
            asked += 1
            return answers.count > 1 ? answers.removeFirst() : answers.first ?? nil
        }
    }

    private let server = Server()
    private var refreshed = 0

    override func setUp() async throws {
        ResponseCache.use(userId: "import-tests")
        ResponseCache.clearAll()
    }

    private func model() -> ImportModel {
        let server = server
        return ImportModel(
            server: ImportServer(status: { server.next() }, send: { _, progress in progress(1); return try server.send.get() }),
            pause: .zero, onDone: { self.refreshed += 1 }
        )
    }

    private func job(_ status: String, done: Int = 0, total: Int = 100, titles: Int = 0, summary: ImportJob.Summary? = nil, error: String? = nil, updatedAt: String? = nil) -> ImportJob {
        ImportJob(_id: "j1", status: status, errorMessage: error, progress: .init(phase: "writing_tv", done: done, total: total, titles: titles), summary: summary, updatedAt: updatedAt)
    }

    private func zip() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "export-\(UUID()).zip")
        try Data([0x50, 0x4B, 3, 4, 0]).write(to: url)
        return url
    }

    private let summary = ImportJob.Summary(titles: 205, minutes: 73421, earliestYear: 2016, unmatched: ["Gone Show"])

    func testItRunsToTheEndAndProgressNeverGoesBackwards() async throws {
        server.send = .success(job("queued"))
        server.answers = [job("processing", done: 40, titles: 12), job("processing", done: 30, titles: 10), job("completed", summary: summary)]
        let model = model()
        await model.start(file: try zip())
        await model.ask()
        XCTAssertEqual(model.state, .working(done: 40, total: 100, titles: 12))
        let lit = model.lit
        await model.ask()
        XCTAssertEqual(model.state, .working(done: 40, total: 100, titles: 12))
        XCTAssertEqual(model.lit, lit)
        await model.follow()
        XCTAssertEqual(model.state, .done(summary))
        XCTAssertEqual(model.lit, 1)
        XCTAssertEqual(refreshed, 1)
    }

    func testReopeningTheAppPicksUpTheServersJob() async throws {
        server.send = .success(job("queued"))
        await model().start(file: try zip())
        server.answers = [job("processing", done: 50, titles: 30)]
        let later = model()
        await later.resume()
        XCTAssertEqual(later.state, .working(done: 50, total: 100, titles: 30))
        XCTAssertEqual(later.lit, 0.05 + 0.95 * 0.5, accuracy: 0.001)
    }

    func testFinishedWhileYouWereAwayIsShownOnce() async throws {
        server.send = .success(job("queued"))
        await model().start(file: try zip())
        server.answers = [job("completed", summary: summary)]
        let later = model()
        await later.resume()
        XCTAssertEqual(later.state, .done(summary))
        later.dismiss()
        XCTAssertEqual(later.state, .idle)
        let after = model()
        await after.resume()
        XCTAssertEqual(after.state, .idle, "an old import isn't news")
    }

    func testAnImportStartedSomewhereElseIsJoined() async throws {
        server.send = .failure(APIError.server(message: "An import is already running. Check back here for progress.", status: 409))
        server.answers = [job("processing", done: 20, titles: 9)]
        let model = model()
        await model.start(file: try zip())
        XCTAssertEqual(model.state, .working(done: 20, total: 100, titles: 9))
    }

    func testTheWrongFileIsSaidPlainly() async throws {
        let text = URL.temporaryDirectory.appending(path: "notes.zip")
        try Data("hello".utf8).write(to: text)
        let model = model()
        await model.start(file: text)
        XCTAssertEqual(model.state, .failed(ImportModel.wrongFile))
        XCTAssertEqual(ImportModel.wrongFile, "That isn't a TV Time export. Look for the .zip they emailed you.")
        server.send = .failure(APIError.server(message: "Could not find TV Time CSV files in that zip.", status: 400))
        await model.start(file: try zip())
        XCTAssertEqual(model.state, .failed(ImportModel.wrongFile))
        server.send = .failure(APIError.server(message: "Zip file is too large (max 50 MB).", status: 400))
        await model.start(file: try zip())
        XCTAssertEqual(model.state, .failed("That file is over 50 MB, which is more than we can take."))
    }

    func testAnImportThatWentQuietCanBeTriedAgain() async throws {
        server.send = .success(job("queued"))
        server.answers = [job("processing", done: 20, updatedAt: "2026-01-01T10:00:00.000Z")]
        let model = model()
        await model.start(file: try zip())
        await model.ask()
        XCTAssertEqual(model.state, .failed(ImportModel.stopped))
    }

    func testNoSignalKeepsWhatItKnew() async throws {
        server.send = .success(job("queued"))
        server.answers = [job("processing", done: 20, titles: 5), nil]
        let model = model()
        await model.start(file: try zip())
        await model.ask()
        await model.ask()
        XCTAssertEqual(model.state, .working(done: 20, total: 100, titles: 5))
    }
}
