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
        onLost: { title in Task { @MainActor in Feedback.failed("Couldn't save \(title). Log it again.") } },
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

    var waiting: Int { open(); return items.count }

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
        var item = item
        if items.isEmpty {
            let mine = loaded
            do { return try await post(item.path, item.body) } catch {
                guard Self.canWait(error), mine != nil, account.withLock({ $0 }) == mine else { throw error }
                item.mayHaveArrived = !Self.neverLeft(error)
            }
            open()
        }
        let first = items.isEmpty
        items.append(item.stamped)
        save()
        if first { onWaiting(); tryAgainSoon() } else { Task { await flush() } }
        return nil
    }

    /// Sends what's waiting, oldest first. Stops at the first sign there's still no signal.
    func flush() async {
        // One at a time. A try that began before the signal came back doesn't count as this one.
        while let flushing { await flushing.value }
        guard waiting > 0 else { return }
        let task = Task { await run() }
        flushing = task
        await task.value
    }

    /// Before reading the diary back: anything still waiting would look undone.
    func settle() async throws {
        guard waiting > 0 else { return }
        await flush()
        if waiting > 0 { throw APIError.transport(URLError(.notConnectedToInternet)) }
    }

    /// Forgets everything waiting for this account.
    func clear() {
        open()
        items = []
        save()
    }

    private func run() async {
        defer { flushing = nil }
        open()
        var sent = false
        let mine = loaded
        while let item = items.first, account.withLock({ $0 }) == mine {
            sending = item.id
            defer { sending = nil }
            do {
                _ = try await post(item.path, item.body)
                sent = true
            } catch APIError.unauthorized {
                break
            } catch {
                // Signed out, or emptied, while it was on its way.
                guard account.withLock({ $0 }) == mine, let at = items.firstIndex(where: { $0.id == item.id }) else { break }
                if Self.canWait(error), !Self.neverLeft(error) { items[at].mayHaveArrived = true }
                if Self.isBroken(error), item.breaks < 4 {
                    items[at].breaks += 1
                    save()
                    break
                }
                save()
                if Self.canWait(error), !Self.isBroken(error) { break }
                onLost(item.title)
            }
            // Signed out while it was on its way: its file belongs to someone else now.
            guard loaded == mine else { return }
            items.removeAll { $0.id == item.id }
            save()
        }
        if sent { onSent() }
        if items.isEmpty { again?.cancel(); again = nil } else { tryAgainSoon() }
    }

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
    }

    private var file: URL? { loaded.map { folder.appending(path: "\($0).json") } }

    private func save() {
        guard let file else { return }
        if items.isEmpty { try? FileManager.default.removeItem(at: file); return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(items).write(to: file, options: .atomic)
    }
}
