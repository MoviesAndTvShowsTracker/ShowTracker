import Foundation

@MainActor
@Observable
final class BrowseModel {
    private(set) var items: [MediaItem] = []
    private(set) var total: Int?
    private(set) var loading = true
    private(set) var failed = false

    @ObservationIgnored private var query: BrowseQuery?
    @ObservationIgnored private var page = 1
    @ObservationIgnored private var pages = 1
    @ObservationIgnored private var loadingMore = false

    /// Two screens of posters before the last one.
    nonisolated static func wantsMore(at index: Int, of count: Int) -> Bool { index >= count - 24 }

    func load(_ query: BrowseQuery, again: Bool = false) async {
        guard again || self.query != query || failed else { return }
        if self.query != query {
            items = []
            total = nil
        }
        self.query = query
        loading = true
        failed = false
        do {
            let first = try await TMDBService.titles(query.request)
            guard self.query == query else { return }
            items = Self.once(first.results)
            total = first.total_results
            page = 1
            pages = first.total_pages ?? 1
            loading = false
        } catch {
            guard self.query == query else { return }
            loading = false
            // Left mid-way: coming back loads it again.
            if Task.isCancelled { self.query = nil } else { failed = true }
        }
    }

    func loadMore() async {
        guard let query, !loading, !loadingMore, page < min(pages, 500) else { return }
        loadingMore = true
        defer { loadingMore = false }
        guard let more = try? await TMDBService.titles(query.request, page: page + 1), self.query == query else { return }
        items = Self.once(items + more.results)
        page += 1
    }

    /// Popularity moves between pages, so a title can come back on the next one.
    private static func once(_ items: [MediaItem]) -> [MediaItem] {
        var seen = Set<Int>()
        return items.filter { $0.poster_path != nil && seen.insert($0.id).inserted }
    }
}
