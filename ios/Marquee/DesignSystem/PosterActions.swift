import SwiftUI
import UIKit

/// Does what a poster's press-and-hold menu says, from any screen.
extension LibraryEntry {
    init(kind: Kind, id: Int, title: String, posterPath: String?) {
        self.init(kind: kind, id: String(id), title: title, posterPath: posterPath, year: nil, rating: nil,
                  lists: [], activityAt: nil, watched: nil, aired: nil)
    }

    var link: URL { URL(string: "https://www.themoviedb.org/\(kind.rawValue)/\(id)")! }

    @MainActor
    func actions(released: Bool = true) -> [QuickAction] {
        QuickAction.menu(kind, LibraryStore.shared.entry(key), loaded: LibraryStore.shared.isLoaded, released: released)
    }

    @MainActor
    func perform(_ action: QuickAction) {
        Task {
            do {
                switch action {
                case .watched, .watchAgain:
                    Haptics.thud()
                    try await logToday()
                    Feedback.done("\(title), logged today")
                case .rate:
                    try await openSheet()
                case .watchlist(let on):
                    Haptics.seat()
                    try await setWatchlist(on)
                case .favourite(let on):
                    Haptics.seat()
                    try await setFavourite(on)
                case .share:
                    share()
                }
            } catch {
                Haptics.error()
                Feedback.failed("That didn't save. Try again.")
            }
        }
    }

    private func logToday(_ draft: LogDetailsDraft = LogDetailsDraft()) async throws {
        let runtime = (try? await TMDBService.movieDetail(id: Int(id) ?? 0))?.runtime
        try await DiaryService.addMovieWatched(
            MovieIdBody(movieId: id, movieTitle: title, moviePosterImage: posterPath, movieRuntime: runtime.map(String.init)),
            rating: draft.rating, watchedAt: draft.day == .today ? nil : draft.day.date(), note: draft.note.isEmpty ? nil : draft.note
        )
        HomeService.clearCache()
    }

    /// Rating something you've already seen changes that watch. It doesn't log another.
    @MainActor
    private func openSheet() async throws {
        let subject = LogDetailsSubject(title: title, subtitle: kind == .tv ? "The whole show" : nil, posterPath: posterPath)
        let known = LibraryStore.shared.entry(key)
        let sheet: LogDetailsSheet
        if kind == .tv {
            sheet = LogDetailsSheet(subject: subject, mode: .rate, initial: LogDetailsDraft(rating: known?.rating.map { Double($0) / 2 }), showsRating: true) {
                try await DiaryService.rateShow(tvId: id, rating: $0.rating ?? 0)
            }
        } else if (known?.watched ?? 0) > 0, let play = try await DiaryService.movieWatched(id: id).plays?.first {
            let day = play.date.map { WatchDay.from($0) } ?? .today
            sheet = LogDetailsSheet(
                subject: subject, mode: .edit, initial: LogDetailsDraft(day: day, rating: play.stars > 0 ? play.stars : nil, note: play.noteText ?? ""), showsRating: true
            ) {
                _ = try await DiaryService.updateFilmPlay(
                    playId: play.id, watchedAt: $0.day == day ? nil : $0.day.date(timeOf: play.date), note: $0.note, rating: $0.ratingChange(from: play.stars)
                )
            }
        } else {
            sheet = LogDetailsSheet(subject: subject, mode: .new, showsRating: true) { try await logToday($0) }
        }
        LogSheetHost.shared.current = .init(sheet: sheet)
    }

    /// For the wall, which isn't SwiftUI and can't use a ShareLink.
    @MainActor
    private func share() {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        guard let top else { return }
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }

    func setFavourite(_ on: Bool) async throws {
        switch (kind, on) {
        case (.movie, true): try await DiaryService.addMovieFavorite(movieBody)
        case (.movie, false): try await DiaryService.removeMovieFavorite(id: id)
        case (.tv, true): try await DiaryService.addTVFavorite(showBody)
        case (.tv, false): try await DiaryService.removeTVFavorite(id: id)
        }
    }

    func setWatchlist(_ on: Bool) async throws {
        switch (kind, on) {
        case (.movie, true): try await DiaryService.addMovieWatchlist(movieBody)
        case (.movie, false): try await DiaryService.removeMovieWatchlist(id: id)
        case (.tv, true): try await DiaryService.addTVWatchlist(showBody)
        case (.tv, false): try await DiaryService.removeTVWatchlist(id: id)
        }
        HomeService.clearCache()
    }

    private var movieBody: MovieIdBody { MovieIdBody(movieId: id, movieTitle: title, moviePosterImage: posterPath, movieRuntime: nil) }
    private var showBody: TVIdBody { TVIdBody(tvId: id, tvTitle: title, tvPosterImage: posterPath) }
}

/// The same menu, for a UIKit wall.
extension UIMenu {
    @MainActor
    static func poster(_ entry: LibraryEntry) -> UIMenu {
        UIMenu(title: entry.title, children: entry.actions().map { action in
            UIAction(title: action.title, image: UIImage(systemName: action.symbol)) { _ in entry.perform(action) }
        })
    }
}

/// Seen: one small lit seat in the corner of the poster.
struct SeenSeat: View {
    @Environment(\.marqueeTheme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(theme.seat)
            .frame(width: 18, height: 20)
            .padding(2.5)
            .background(.white, in: RoundedRectangle(cornerRadius: 10.5, style: .continuous))
            .padding(5)
            .allowsHitTesting(false)
            .accessibilityLabel("Seen")
    }
}

private struct PosterActions: ViewModifier {
    let entry: LibraryEntry
    let released: Bool

    func body(content: Content) -> some View {
        content.contextMenu {
            ForEach(entry.actions(released: released), id: \.self) { action in
                if action == .share {
                    ShareLink(item: entry.link, subject: Text(entry.title)) { Label(action.title, systemImage: action.symbol) }
                } else {
                    Button(action.title, systemImage: action.symbol) { entry.perform(action) }
                }
            }
        }
    }
}

extension View {
    func posterActions(_ entry: LibraryEntry, released: Bool = true) -> some View { modifier(PosterActions(entry: entry, released: released)) }

    /// The seen seat, on a poster's own frame.
    func seenSeat(_ id: Int, kind: MediaKind) -> some View {
        overlay(alignment: .topTrailing) { if LibraryStore.shared.hasSeen(id, kind: kind) { SeenSeat() } }
    }

    /// For a catalogue poster: the seen seat and the press-and-hold menu.
    func catalogQuickActions(_ item: MediaItem, kind: MediaKind) -> some View {
        seenSeat(item.id, kind: kind).posterActions(
            LibraryEntry(kind: kind == .movie ? .movie : .tv, id: item.id, title: item.displayTitle, posterPath: item.poster_path),
            released: !FilmPageLogic.isUnreleased(item.release_date, today: .now, calendar: .current)
        )
    }

    /// The same menu for something already in your diary. No seat: you know you've seen it.
    @ViewBuilder
    func diaryQuickActions(id: String, title: String, posterPath: String?, kind: MediaKind) -> some View {
        if let number = Int(id) {
            posterActions(LibraryEntry(kind: kind == .movie ? .movie : .tv, id: number, title: title, posterPath: posterPath))
        } else {
            self
        }
    }
}
