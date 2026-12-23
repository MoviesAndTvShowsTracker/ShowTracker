import Foundation

/// The lists on Search. Saved copies show at once and are renewed after six hours.
@MainActor
@Observable
final class DiscoverModel {
    private(set) var lists: [String: [MediaItem]] = [:]
    private(set) var failed: Set<String> = []
    @ObservationIgnored private var loading: Set<String> = []

    private static let maxAge: TimeInterval = 6 * 60 * 60

    func load(_ key: String, _ requests: [DiscoverRequest], force: Bool = false) async {
        guard !requests.isEmpty, !loading.contains(key), force || lists[key] == nil || failed.contains(key) else { return }
        loading.insert(key)
        defer { loading.remove(key) }
        if lists[key] == nil {
            lists[key] = ResponseCache.load([MediaItem].self, key: key, maxAge: .infinity)
        }
        if !force, lists[key] != nil, ResponseCache.load([MediaItem].self, key: key, maxAge: Self.maxAge) != nil { return }
        do {
            let fresh = try await Self.fetch(requests)
            lists[key] = fresh
            failed.remove(key)
            ResponseCache.store(fresh, key: key)
        } catch {
            if !Task.isCancelled { failed.insert(key) }
        }
    }

    private static func fetch(_ requests: [DiscoverRequest]) async throws -> [MediaItem] {
        try await withThrowingTaskGroup(of: (Int, [MediaItem]).self) { group in
            for (index, request) in requests.enumerated() {
                group.addTask { (index, try await TMDBService.titles(request).results.filter { $0.poster_path != nil }) }
            }
            var pages = Array(repeating: [MediaItem](), count: requests.count)
            for try await (index, items) in group { pages[index] = items }
            return DiscoverShelf.takeTurns(pages)
        }
    }
}
