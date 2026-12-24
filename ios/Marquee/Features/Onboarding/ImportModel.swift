import Foundation

struct ImportServer: Sendable {
    var status: @Sendable () async -> ImportJob?
    var send: @Sendable ([URL], @escaping @Sendable (Double) -> Void) async throws -> ImportJob?

    static let live = ImportServer(
        status: { try? await DiaryService.importStatus().job },
        send: { files, progress in try await DiaryService.sendHistory(files, progress: progress).job }
    )
}

/// Your history from another app, coming in. The server does the work, so this only sends the files and watches.
@MainActor
@Observable
final class ImportModel {
    enum State: Equatable {
        case idle, uploading(Double), working(done: Int, total: Int, titles: Int), done(ImportJob.Summary), failed(String)
    }

    static let wrongFile = "We couldn't read that file. Choose the one you got from Letterboxd, Trakt, Simkl, IMDb or TV Time, just as it came."
    static let tooLarge = "That file is over 50 MB, which is more than we can take."
    static let stopped = "It stopped part way. Choose the file again and it carries on from there."
    static let shared = ImportModel()
    private static let key = "import.following"
    /// The server saves progress every second or so. This long without any means it restarted.
    private static let quiet: TimeInterval = 10 * 60
    private static let mostBytes = 50 * 1024 * 1024

    private(set) var state = State.idle
    /// The share of the room that's lit. The upload is the first twentieth. Only ever goes up.
    private(set) var lit = 0.0
    /// Where it's coming from, once the server has looked inside.
    private(set) var source: ImportSource?

    @ObservationIgnored private let server: ImportServer
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private let onDone: @MainActor () -> Void
    @ObservationIgnored private var run = 0

    init(server: ImportServer = .live, pause: Duration = .seconds(2), onDone: @escaping @MainActor () -> Void = ImportModel.refreshEverything) {
        self.server = server
        self.pause = pause
        self.onDone = onDone
    }

    var isRunning: Bool {
        switch state {
        case .uploading, .working: true
        default: false
        }
    }

    /// True while there's an import of yours to tell you about.
    private var following: Bool {
        get { ResponseCache.load(Bool.self, key: Self.key, maxAge: .infinity) ?? false }
        set { newValue ? ResponseCache.store(true, key: Self.key) : ResponseCache.clear(Self.key) }
    }

    func start(files: [URL]) async {
        guard !isRunning else { return }
        run += 1
        let mine = run
        lit = 0
        source = nil
        let scoped = files.filter { $0.startAccessingSecurityScopedResource() }
        defer { for file in scoped { file.stopAccessingSecurityScopedResource() } }
        guard !files.isEmpty, files.allSatisfy(Self.isReadable) else { state = .failed(Self.wrongFile); return }
        guard Self.size(of: files) <= Self.mostBytes else { state = .failed(Self.tooLarge); return }
        state = .uploading(0)
        do {
            let job = try await server.send(files) { share in Task { @MainActor in self.sent(share, mine) } }
            guard mine == run else { return }
            following = true
            state = .working(done: 0, total: 0, titles: 0)
            lit = max(lit, 0.05)
            take(job)
        } catch APIError.server(_, 409) {
            // Already going, from another phone or the website.
            guard mine == run else { return }
            following = true
            state = .working(done: 0, total: 0, titles: 0)
            await ask()
        } catch {
            guard mine == run else { return }
            state = .failed(Self.words(for: error))
        }
    }

    /// Picks up an import that was going when you left.
    func resume() async {
        guard state == .idle, following else { return }
        await ask()
    }

    /// Settings also joins one started somewhere else.
    func join() async {
        guard state == .idle, let job = await server.status(), ["queued", "processing"].contains(job.status) else { return }
        guard !Self.isQuiet(job) else { return }
        following = true
        take(job)
    }

    /// Keeps asking for as long as someone is looking.
    func follow() async {
        while !Task.isCancelled, isRunning {
            if case .working = state { await ask() }
            if isRunning { try? await Task.sleep(for: pause) }
        }
    }

    func ask() async {
        let mine = run
        let job = await server.status()
        if mine == run { take(job) }
    }

    /// Done with the news, good or bad.
    func dismiss() {
        guard !isRunning else { return }
        following = false
        state = .idle
        source = nil
        lit = 0
    }

    /// The next account starts from nothing.
    func reset() {
        run += 1
        state = .idle
        source = nil
        lit = 0
    }

    private func sent(_ share: Double, _ mine: Int) {
        guard mine == run, case .uploading(let before) = state else { return }
        state = .uploading(max(before, share))
        lit = max(lit, share * 0.05)
    }

    private func take(_ job: ImportJob?) {
        guard let job else { return }
        source = job.source.flatMap(ImportSource.init) ?? source
        switch job.status {
        case "completed":
            let summary = job.summary ?? ImportJob.Summary(titles: 0, minutes: 0, earliestYear: nil, unmatched: nil)
            onDone()
            following = true
            lit = 1
            state = .done(summary)
        case "failed":
            state = .failed(job.errorMessage ?? Self.stopped)
        default:
            if Self.isQuiet(job) { state = .failed(Self.stopped); return }
            var (done, total, titles) = (job.progress?.done ?? 0, job.progress?.total ?? 0, job.progress?.titles ?? 0)
            if case .working(let d, let t, let n) = state { (done, total, titles) = (max(done, d), max(total, t), max(titles, n)) }
            state = .working(done: done, total: total, titles: titles)
            lit = max(lit, 0.05 + 0.95 * (total > 0 ? min(1, Double(done) / Double(total)) : 0))
        }
    }

    private static func isQuiet(_ job: ImportJob) -> Bool {
        job.updatedAt.flatMap(ISODate.parse).map { Date.now.timeIntervalSince($0) > quiet } ?? false
    }

    /// The server looks inside. This only saves sending a photo.
    private static func isReadable(_ file: URL) -> Bool {
        ["zip", "csv", "json"].contains(file.pathExtension.lowercased())
    }

    private static func size(of files: [URL]) -> Int {
        files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    private static func words(for error: Error) -> String {
        switch error as? APIError {
        case .server(let message, 400): message
        case .transport: "Couldn't send the file. Check your connection and try again."
        default: "Something went wrong on our side. Try again in a minute."
        }
    }

    /// The whole diary just changed.
    static func refreshEverything() {
        ResponseCache.clearAll()
        Freshness.shared.invalidateAll()
        Task { await LibraryStore.shared.refresh(force: true) }
    }
}
