import Foundation
import Observation

enum LibraryChange {
    case add(LibraryEntry, to: LibraryList)
    case remove(id: String, kind: LibraryEntry.Kind, from: LibraryList, everyPlay: Bool = false)
    /// Stars, 0.5 to 5. Nil or 0 clears.
    case rate(id: String, kind: LibraryEntry.Kind, rating: Double?)
    case progress(id: String, watched: Int)
}

/// Every title in the diary, kept on the phone. Changes land here first and the server confirms them.
@MainActor
@Observable
final class LibraryStore {
    static let shared = LibraryStore()

    /// What an entry was before a change, to put back if the save fails.
    struct Undo {
        fileprivate let key: String
        fileprivate let entry: LibraryEntry?
        fileprivate let index: Int
    }

    /// Newest activity first.
    private(set) var entries: [LibraryEntry] { didSet { index() } }
    /// True once there's something real to show: a saved copy, or the server's answer.
    private(set) var isLoaded = false
    private(set) var loading = false
    private(set) var error: String?

    // Badges ask about every poster on screen, so these are worked out once per change.
    private(set) var filmPlays: [Int: Int] = [:]
    private(set) var filmWatchlist: Set<Int> = []
    private(set) var showsSeen: Set<Int> = []
    private(set) var showWatchlist: Set<Int> = []
    private var byKey: [String: LibraryEntry] = [:]

    func entry(_ key: String) -> LibraryEntry? { byKey[key] }
    func hasSeen(_ id: Int, kind: MediaKind) -> Bool { kind == .movie ? filmPlays[id] != nil : showsSeen.contains(id) }

    @ObservationIgnored private var changes = 0
    private static let cacheKey = "library.v1"

    init(entries: [LibraryEntry] = []) {
        self.entries = entries
        index()
    }

    // MARK: - Loading

    /// The saved copy, so the wall is there on the first frame.
    func loadSaved() {
        guard !isLoaded else { return }
        if UITestingFixtures.isEnabled {
            entries = UITestingFixtures.libraryEntries
            isLoaded = true
        } else if let saved = ResponseCache.load([LibraryEntry].self, key: Self.cacheKey, maxAge: .infinity) {
            entries = saved
            isLoaded = true
        }
    }

    func refresh(force: Bool = false) async {
        loadSaved()
        guard !UITestingFixtures.isEnabled, !loading,
              force || !isLoaded || Freshness.shared.isStale("library", window: 300) else { return }
        loading = true
        defer { loading = false }
        do {
            try await Outbox.shared.settle()
            var before: Int
            var fresh: [LibraryEntry]
            repeat {
                // Something was logged while this was on its way: the answer may be from before it.
                before = changes
                fresh = try await DiaryService.libraryAll()
            } while before != changes
            if fresh != entries { entries = fresh }
            isLoaded = true
            error = nil
            Freshness.shared.markLoaded("library")
            ResponseCache.store(fresh, key: Self.cacheKey)
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Keeps changes made without a signal, so they're here after a restart.
    func keep() { ResponseCache.store(entries, key: Self.cacheKey) }

    /// The next account starts empty.
    func reset() {
        changes += 1
        entries = []
        isLoaded = false
        error = nil
    }

    // MARK: - Changes

    @discardableResult
    func apply(_ change: LibraryChange) -> Undo {
        switch change {
        case .add(let given, let list):
            return edit(given.key, toFront: true, orCreate: given) { entry in
                entry.lists.insert(list)
                if list == .watched, entry.kind == .movie {
                    entry.lists.remove(.watchlist)
                    entry.watched = (entry.watched ?? 0) + 1
                }
            }
        case .remove(let id, let kind, let list, let everyPlay):
            return edit(LibraryEntry.key(kind, id)) { entry in
                if list == .watched, kind == .movie, !everyPlay, let plays = entry.watched, plays > 1 {
                    entry.watched = plays - 1
                    return
                }
                if list == .watched { entry.watched = nil }
                entry.lists.remove(list)
            }
        case .rate(let id, let kind, let rating):
            return edit(LibraryEntry.key(kind, id)) { $0.rating = rating.flatMap { $0 > 0 ? Int(($0 * 2).rounded()) : nil } }
        case .progress(let id, let watched):
            return edit(LibraryEntry.key(.tv, id), toFront: true) { $0.watched = watched }
        }
    }

    func restore(_ undo: Undo) {
        changes += 1
        var all = entries
        all.removeAll { $0.key == undo.key }
        if let entry = undo.entry { all.insert(entry, at: min(undo.index, all.count)) }
        entries = all
    }

    /// What the server says about a show after a change to its episodes.
    func absorb(_ track: TrackingRecord?) {
        guard let track, let lists = Self.lists(for: track.status) else { return }
        let new = LibraryEntry(kind: .tv, id: track.tvId, title: track.tvTitle ?? "", posterPath: track.posterPath, year: nil,
                               rating: nil, lists: [], activityAt: nil, watched: nil, aired: nil)
        edit(new.key, toFront: true, orCreate: new) { entry in
            entry.lists = entry.lists.intersection([.favourites]).union(lists)
            entry.watched = track.watchedEpisodeCount ?? entry.watched
            entry.aired = track.airedEpisodeCount ?? track.totalEpisodes ?? entry.aired
        }
    }

    private static func lists(for status: String?) -> Set<LibraryList>? {
        switch status {
        case "watching": [.watching]
        case "rewatching": [.watching, .watched]
        case "completed": [.watched]
        case "paused", "dropped": [.paused]
        default: nil
        }
    }

    @discardableResult
    private func edit(_ key: String, toFront: Bool = false, orCreate new: LibraryEntry? = nil, _ body: (inout LibraryEntry) -> Void) -> Undo {
        changes += 1
        let index = entries.firstIndex { $0.key == key }
        let old = index.map { entries[$0] }
        let undo = Undo(key: key, entry: old, index: index ?? 0)
        guard var entry = old ?? new else { return undo }
        body(&entry)
        if toFront { entry.activityAt = .now }
        var all = entries
        if let index { all.remove(at: index) }
        if !entry.lists.isEmpty { all.insert(entry, at: toFront ? 0 : index ?? 0) }
        entries = all
        return undo
    }

    private func index() {
        var plays: [Int: Int] = [:], wanted: Set<Int> = [], seen: Set<Int> = [], queued: Set<Int> = []
        for entry in entries {
            guard let id = Int(entry.id) else { continue }
            switch entry.kind {
            case .movie:
                if entry.lists.contains(.watched) { plays[id] = max(1, entry.watched ?? 1) }
                if entry.lists.contains(.watchlist) { wanted.insert(id) }
            case .tv:
                if !entry.lists.isDisjoint(with: [.watching, .watched, .paused]) { seen.insert(id) }
                if entry.lists.contains(.watchlist) { queued.insert(id) }
            }
        }
        byKey = Dictionary(entries.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        filmPlays = plays
        filmWatchlist = wanted
        showsSeen = seen
        showWatchlist = queued
    }

    /// The last film or show you rated 4 or more, for "Because you loved".
    func loved(_ kind: LibraryEntry.Kind) -> (id: Int, title: String)? {
        entries.first { $0.kind == kind && $0.lists.contains(.watched) && ($0.rating ?? 0) >= 8 }
            .flatMap { entry in Int(entry.id).map { ($0, entry.title) } }
    }
}
