import Foundation
import Observation

/// The calls behind watching with someone, so tests can stand in for them.
struct PairServer {
    var load: @MainActor () async throws -> Pair
    var send: @MainActor (_ path: String, _ body: PairBody) async throws -> Pair
    var preview: @MainActor (_ code: String) async throws -> PairPreview
    var watched: @MainActor (MarkEpisodeBody) async throws -> TrackingShowResponse?
    /// Whether theirs went too, and where you are now.
    var unwatched: @MainActor (MarkEpisodeBody) async throws -> (both: Bool, tracking: TrackingRecord?)

    private struct Undone: Decodable, Sendable {
        let both: Bool?
        let tracking: TrackingRecord?
    }

    /// Never through the outbox: the server has to look at their diary before it writes in it.
    static let live = PairServer(
        load: { try await APIClient.shared.get("/api/pair") },
        send: { try await APIClient.shared.post("/api/pair/\($0)", body: $1) },
        preview: { try await APIClient.shared.get("/api/pair/invite/\($0)") },
        watched: { try await APIClient.shared.post("/api/pair/watched", body: $0) },
        unwatched: {
            let answer: Undone = try await APIClient.shared.post("/api/pair/unwatched", body: $0)
            return (answer.both ?? false, answer.tracking)
        }
    )
}

struct PairBody: Encodable, Sendable {
    var tvIds: [String]?
    var name: String?
    var code: String?
    var tvId: String?
    var on: Bool?
    var ids: [String]?
    var there: Bool?
}

/// Who you watch with, which shows, and how far they are. Every screen reads this one.
@MainActor
@Observable
final class PairStore {
    static let shared = PairStore()
    private static let cacheKey = "pair"

    private(set) var pair: Pair
    /// The server has this. Older ones don't, and then nothing about it shows.
    private(set) var isKnown: Bool

    @ObservationIgnored private let server: PairServer
    /// Goes up with every change, so an answer from before it is dropped.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var opened: Bool

    init(pair: Pair? = nil, server: PairServer = .live) {
        self.pair = pair ?? Pair()
        self.server = server
        isKnown = pair != nil
        opened = pair != nil
    }

    var isOn: Bool { pair.status == .on }
    var name: String { pair.name ?? "Someone" }
    /// Shows you've both said yes to.
    var shared: [PairShow] { isOn ? pair.shows.filter { $0.sharing == .both } : [] }
    /// Shows they'd like to share.
    var asking: [PairShow] { isOn ? pair.shows.filter { $0.sharing == .them } : [] }

    func show(_ tvId: String) -> PairShow? { shared.first { $0.tvId == tvId } }

    /// You're both about to watch this one, so it can go in both diaries.
    func isInStep(_ tvId: String, next: EpisodePointer?) -> Bool {
        guard let next, let them = show(tvId)?.theirs, !them.rewatching else { return false }
        return next.isSame(as: them.next)
    }

    // MARK: - Loading

    func refresh() async {
        if !opened {
            opened = true
            if let saved = ResponseCache.load(Pair.self, key: Self.cacheKey) { (pair, isKnown) = (saved, true) }
        }
        let before = changes
        do {
            let fresh = try await server.load()
            guard before == changes else { return }
            adopt(fresh)
            Freshness.shared.markLoaded(Self.cacheKey)
        } catch APIError.server(_, 404) {
            isKnown = false
        } catch {}
    }

    /// They may have watched something since, so this is asked for often and kept short.
    func refreshIfStale() async {
        if Freshness.shared.isStale(Self.cacheKey, window: 15) { await refresh() }
    }

    func reset() {
        changes += 1
        (pair, isKnown, opened) = (Pair(), false, false)
    }

    private func adopt(_ fresh: Pair) {
        isKnown = true
        if pair != fresh { pair = fresh }
        if self === Self.shared { ResponseCache.store(fresh, key: Self.cacheKey) }
    }

    // MARK: - The two of you

    func invite(_ tvIds: [String], name: String?) async throws { try await send("invite", PairBody(tvIds: tvIds, name: name)) }
    func preview(_ code: String) async throws -> PairPreview { try await server.preview(code) }
    func accept(_ code: String, name: String?) async throws { try await send("accept", PairBody(name: name, code: code)) }
    func share(_ tvId: String, _ on: Bool) async throws { try await send("share", PairBody(tvId: tvId, on: on)) }
    func leave() async throws { try await send("leave", PairBody()) }

    /// Clears news. `there: false` takes those episodes out of your diary again.
    func answer(_ news: [PairNews], there: Bool) async throws { try await send("news", PairBody(ids: news.map(\.id), there: there)) }

    private func send(_ path: String, _ body: PairBody) async throws {
        changes += 1
        let now = changes
        let fresh = try await server.send(path, body)
        if now == changes { adopt(fresh) }
    }

    // MARK: - Watching together

    /// Logs it in both diaries. Theirs moves on straight away, and back again if it didn't save.
    func watched(_ body: MarkEpisodeBody, then next: EpisodePointer?) async throws -> TrackingShowResponse? {
        try await save(body, orBack: move(body, then: next))
    }

    /// Shows theirs as moved on, before it's saved. Hands back where they were.
    func move(_ body: MarkEpisodeBody, then next: EpisodePointer?) -> PairPlace? {
        changes += 1
        let before = show(body.tvId)?.theirs
        edit(body.tvId) { them in
            them.next = next
            them.seen.append("\(body.seasonNumber)-\(body.episodeNumber)")
        }
        return before
    }

    func save(_ body: MarkEpisodeBody, orBack before: PairPlace?) async throws -> TrackingShowResponse? {
        do {
            let answer = try await server.watched(body)
            changes += 1
            return answer
        } catch {
            changes += 1
            if let before { edit(body.tvId) { $0 = before } }
            // They may have moved on, or stopped sharing.
            if self === Self.shared { Task { await refresh() } }
            throw error
        }
    }

    func unwatched(_ body: MarkEpisodeBody) async throws -> (both: Bool, tracking: TrackingRecord?) {
        changes += 1
        let answer = try await server.unwatched(body)
        changes += 1
        if answer.both {
            edit(body.tvId) { them in
                them.next = EpisodePointer(season: body.seasonNumber, episode: body.episodeNumber, name: body.episodeName)
                them.seen.removeAll { $0 == "\(body.seasonNumber)-\(body.episodeNumber)" }
            }
        }
        return answer
    }

    private func edit(_ tvId: String, _ change: (inout PairPlace) -> Void) {
        guard let index = pair.shows.firstIndex(where: { $0.tvId == tvId }), var them = pair.shows[index].theirs else { return }
        change(&them)
        pair.shows[index].theirs = them
    }
}
