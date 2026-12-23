import Foundation
import Observation

/// What the user has watched or queued, so catalogue posters can show badges
/// and long-press actions without opening the film page. Reads the library; keeps nothing itself.
@MainActor
@Observable
final class FilmDiaryIndex {
    static let shared = FilmDiaryIndex()
    private var library: LibraryStore { .shared }

    var watchCounts: [Int: Int] { library.filmPlays }
    var watchlist: Set<Int> { library.filmWatchlist }
    /// Most recent film rated 4+ (out of 5), for "Because you loved".
    var loved: (id: Int, title: String)? { library.loved(.movie) }
    /// True once the diary has loaded; menus show only safe actions before that.
    var isLoaded: Bool { library.isLoaded }

    func refresh(force: Bool = false) async { await library.refresh(force: force) }

    func toggleWatchlist(_ item: MediaItem) async throws {
        if watchlist.contains(item.id) {
            try await DiaryService.removeMovieWatchlist(id: String(item.id))
        } else {
            try await DiaryService.addMovieWatchlist(body(item))
        }
        HomeService.clearCache()
    }

    private func body(_ item: MediaItem) -> MovieIdBody {
        MovieIdBody(
            movieId: String(item.id),
            movieTitle: item.displayTitle,
            moviePosterImage: item.poster_path,
            movieRuntime: nil
        )
    }
}
