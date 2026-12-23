import Foundation
import Observation

/// Shows the user has watched or queued, for catalogue badges and long-press actions. Reads the library.
@MainActor
@Observable
final class TVDiaryIndex {
    static let shared = TVDiaryIndex()
    private var library: LibraryStore { .shared }

    var seen: Set<Int> { library.showsSeen }
    var watchlist: Set<Int> { library.showWatchlist }
    /// Most recently finished show rated 4+ (out of 5), for "Because you loved".
    var loved: (id: Int, title: String)? { library.loved(.tv) }
    /// True once the diary has loaded; menus show only safe actions before that.
    var isLoaded: Bool { library.isLoaded }

    func mark(_ id: Int) -> DiaryStatusMark? {
        if seen.contains(id) { return .watched }
        return watchlist.contains(id) ? .watchlist : nil
    }

    func refresh(force: Bool = false) async { await library.refresh(force: force) }

    func toggleWatchlist(_ item: MediaItem) async throws {
        if watchlist.contains(item.id) {
            try await DiaryService.removeTVWatchlist(id: String(item.id))
        } else {
            try await DiaryService.addTVWatchlist(TVIdBody(tvId: String(item.id), tvTitle: item.displayTitle, tvPosterImage: item.poster_path))
        }
        HomeService.clearCache()
    }
}
