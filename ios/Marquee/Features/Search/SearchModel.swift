import Foundation

/// What the server found for the words in the field. Only the newest question gets to answer.
@MainActor
@Observable
final class SearchModel {
    typealias Search = @Sendable (_ query: String, _ page: Int) async throws -> TMDBPaged<MediaItem>

    var query = ""
    private(set) var results: [MediaItem] = []
    /// The words `results` belong to.
    private(set) var answered = ""
    private(set) var searching = false
    private(set) var failed = false

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var page = 1
    @ObservationIgnored private var pages = 1
    @ObservationIgnored private var loadingMore = false
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private let ask: Search

    init(delay: Duration = .milliseconds(250), ask: @escaping Search = { try await TMDBService.search(query: $0, page: $1) }) {
        self.delay = delay
        self.ask = ask
    }

    var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    func search() async {
        let words = words
        guard words != answered || failed else { return }
        generation += 1
        let mine = generation
        failed = false
        guard !words.isEmpty else {
            results = []
            answered = ""
            searching = false
            return
        }
        searching = true
        defer { if mine == generation { searching = false } }
        if delay > .zero { try? await Task.sleep(for: delay) }
        guard !Task.isCancelled, mine == generation else { return }
        do {
            let found = try await ask(words, 1)
            guard mine == generation else { return }
            results = Self.once(found.results)
            page = 1
            pages = found.total_pages ?? 1
            answered = words
        } catch {
            guard mine == generation, !Task.isCancelled else { return }
            results = []
            answered = words
            failed = true
        }
    }

    func loadMore() async {
        guard !loadingMore, !searching, !failed, page < pages, page < 10 else { return }
        loadingMore = true
        defer { loadingMore = false }
        let mine = generation
        guard let more = try? await ask(answered, page + 1), mine == generation else { return }
        results = Self.once(results + more.results)
        page += 1
    }

    /// What to show for the words in the field right now: yours at once, the rest when it comes.
    func shown(library: [LibraryEntry], owned: Set<String>) -> [MediaItem] {
        let found = answered == words ? results : SearchRanker.matching(results, query: words)
        let known = Set(found.map(\.key))
        let yours = SearchRanker.library(library, query: words).filter { !known.contains($0.key) }
        return SearchRanker.rank(yours + found, query: words, library: owned)
    }

    private static func once(_ items: [MediaItem]) -> [MediaItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.key).inserted }
    }
}
