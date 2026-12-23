import Foundation
import Network
import os

/// Changes made without a signal. Kept in a file per account, sent later in order, exactly once.
/// The file sits outside Caches, so iOS can't clear it.
actor Outbox {
    typealias Post = @Sendable (_ path: String, _ body: Data) async throws -> Data

    static let shared = Outbox(
        folder: URL.applicationSupportDirectory.appending(path: "outbox"),
        post: { try await APIClient.shared.post($0, json: $1) },
        onWaiting: { Task { @MainActor in Feedback.done("Saved on your phone. It'll sync when you're back.") } },
        onLost: { _ in Task { @MainActor in Feedback.failed("Something hasn't saved yet. It's kept in Settings.") } },
        onSent: { Task { await LibraryStore.shared.refresh(force: true) } }
    )

    private let folder: URL
    private let post: Post
    private let onWaiting: @Sendable () -> Void
    private let onLost: @Sendable (String) -> Void
    private let onSent: @Sendable () -> Void
    private nonisolated let account = OSAllocatedUnfairLock<String?>(initialState: nil)

    private var items: [OutboxItem] = []
    /// Whose items those are.
    private var loaded: String?
    private var sending: UUID?
    private var flushing: Task<Void, Never>?
    private var again: Task<Void, Never>?
    /// The last try found no signal, so new ones wait without trying first.
    private var stuck = false
    /// Answers for the ones a screen is waiting to hear about.
    private var wanted: Set<UUID> = []
    private var answers: [UUID: Result<Data, Error>] = [:]
    private var monitor: NWPathMonitor?

    init(folder: URL, post: @escaping Post, onWaiting: @escaping @Sendable () -> Void, onLost: @escaping @Sendable (String) -> Void, onSent: @escaping @Sendable () -> Void) {
        self.folder = folder
        self.post = post
        self.onWaiting = onWaiting
        self.onLost = onLost
        self.onSent = onSent
    }

    /// Call on sign-in, restore and sign-out. Takes effect at once.
    nonisolated func use(userId: String?) { account.withLock { $0 = userId } }

    /// On their way as soon as there's a signal.
    var waiting: Int { open(); return items.count { $0.aside == nil } }

    /// Set aside: the server broke on them or said no.
    var unsaved: [OutboxItem] { open(); return items.filter { $0.aside != nil } }

    func isWaiting(_ subject: String) -> Bool { open(); return items.contains { $0.subject == subject && $0.id != sending } }

    /// Sends when the signal comes back.
    func watchSignal() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            if path.status == .satisfied { Task { await self?.flush() } }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    /// The server's answer, or nil when it's waiting on the phone (or undid something that was).
    func send(_ item: OutboxItem) async throws -> Data? {
        open()
        // The one it undoes may be on its way right now. See how that ends first.
        while let flushing, let sending, let last = items.last(where: { $0.subject == item.subject }), last.id == sending, item.undoes(last) { await flushing.value }
        if let last = items.lastIndex(where: { $0.subject == item.subject }), item.undoes(items[last]), !items[last].mayHaveArrived {
            items.remove(at: last)
            save()
            return nil
        }
        guard loaded != nil else { return try await post(item.path, item.body) }
        // On the phone first: the app can be closed before the server answers.
        items.append(stuck ? item.stamped : item)
        save()
        guard !stuck else {
            Task { await flush() }
            return nil
        }
        wanted.insert(item.id)
        await flush()
        wanted.remove(item.id)
        return try answers.removeValue(forKey: item.id)?.get()
    }

    /// Tries everything again, the ones set aside too.
    func retry() async {
        open()
        for at in items.indices {
            items[at].aside = nil
            items[at].breaks = 0
        }
        save()
        await flush()
    }

    /// Lets one go, and anything after it about the same thing.
    func discard(_ id: UUID) {
        open()
        guard let at = items.firstIndex(where: { $0.id == id }) else { return }
        let subject = items[at].subject
        items = items.enumerated().filter { $0.offset < at || $0.element.subject != subject }.map(\.element)
        save()
    }

    /// Sends what's waiting, oldest first. Stops at the first sign there's still no signal.
    func flush() async {
        // One at a time. A try that began before the signal came back doesn't count as this one.
        while let flushing { await flushing.value }
        open()
        guard next(after: []) != nil else { return }
        let task = Task { await run() }
        flushing = task
        await task.value
    }

    /// Before reading the diary back: anything still waiting would look undone.
    func settle() async throws {
        guard waiting > 0 else { return }
        await flush()
        if stuck, waiting > 0 { throw APIError.transport(URLError(.notConnectedToInternet)) }
    }

    /// Forgets everything waiting for this account.
    func clear() {
        open()
        items = []
        stuck = false
        save()
    }

    /// The oldest one that may go. One set aside holds back later changes to the same thing.
    private func next(after tried: Set<UUID>) -> OutboxItem? {
        var held: Set<String> = []
        for item in items {
            let ready = switch item.aside {
            case nil: true
            case .broke(let at): Date.now.timeIntervalSince(at) > Self.restBetweenBreaks
            case .refused: false
            }
            if ready, !tried.contains(item.id), !held.contains(item.subject) { return item }
            held.insert(item.subject)
        }
        return nil
    }

    private func run() async {
        defer { flushing = nil }
        open()
        var sent = false
        var tried: Set<UUID> = []
        var stopped = false
        let mine = loaded
        while account.withLock({ $0 }) == mine, let item = next(after: tried) {
            tried.insert(item.id)
            sending = item.id
            defer { sending = nil }
            let result: Result<Data, Error>
            do { result = .success(try await post(item.path, item.body)) } catch { result = .failure(error) }
            // Signed out while it was on its way: the file belongs to someone else now.
            guard account.withLock({ $0 }) == mine, loaded == mine else { return }
            guard let at = items.firstIndex(where: { $0.id == item.id }) else { continue }
            switch result {
            case .success(let data):
                if wanted.contains(item.id) { answers[item.id] = .success(data) } else { sent = true }
                items.remove(at: at)
            case .failure(let error):
                items[at] = items[at].stamped
                if case APIError.unauthorized = error {
                    stopped = true
                } else if Self.canWait(error) {
                    if !Self.neverLeft(error) { items[at].mayHaveArrived = true }
                    if Self.isBroken(error), item.breaks >= 4 {
                        // Said the first time only.
                        if item.breaks == 4 { onLost(item.title) }
                        items[at].aside = .broke(.now)
                    } else {
                        stopped = true
                    }
                    if Self.isBroken(error) { items[at].breaks += 1 }
                } else if wanted.contains(item.id) {
                    // Its screen is still open, and says so there.
                    answers[item.id] = .failure(error)
                    items.remove(at: at)
                } else {
                    items[at].aside = .refused(error.localizedDescription)
                    items[at].mayHaveArrived = false
                    onLost(item.title)
                }
            }
            save()
            if stopped { break }
        }
        if stopped {
            // From here they go later than they happened.
            items = items.map(\.stamped)
            save()
            if !stuck { onWaiting() }
        }
        stuck = stopped
        if sent { onSent() }
        if items.contains(where: { if case .refused = $0.aside { false } else { true } }) { tryAgainSoon() } else { again?.cancel(); again = nil }
    }

    private static let restBetweenBreaks: TimeInterval = 600

    /// A sleeping server doesn't change the signal, so look again now and then.
    private func tryAgainSoon() {
        guard again == nil else { return }
        again = Task {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            again = nil
            await flush()
        }
    }

    /// No signal, a server that's down, or one asking us to slow down.
    static func canWait(_ error: Error) -> Bool {
        switch error as? APIError {
        case .transport(let cause): (cause as? URLError)?.code != .cancelled && !(cause is CancellationError)
        case .server(_, let status): status >= 500 || status == 429
        default: false
        }
    }

    /// There was no way to reach the server at all, so it can't have it.
    private static func neverLeft(_ error: Error) -> Bool {
        guard case .transport(let cause) = error as? APIError, let code = (cause as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff].contains(code)
    }

    private static func isBroken(_ error: Error) -> Bool {
        if case .server(_, 500) = error as? APIError { true } else { false }
    }

    // MARK: - The file

    private func open() {
        let now = account.withLock { $0 }
        guard now != loaded else { return }
        loaded = now
        items = file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([OutboxItem].self, from: $0) } ?? []
        // The app may have closed before these were stamped.
        items = items.map(\.stamped)
        stuck = items.contains { $0.aside == nil }
    }

    private var file: URL? { loaded.map { folder.appending(path: "\($0).json") } }

    private func save() {
        guard let file else { return }
        if items.isEmpty { try? FileManager.default.removeItem(at: file); return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(items).write(to: file, options: .atomic)
    }
}
