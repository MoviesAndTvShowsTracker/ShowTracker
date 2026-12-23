import Foundation

/// What pressing and holding a poster offers. One list, for rails, grids and the Library wall.
enum QuickAction: Hashable, Sendable {
    case watched, watchAgain, rate
    case watchlist(Bool), favourite(Bool)
    case share

    /// `entry` is what your library knows about the title; nil when it isn't in it.
    /// Until the library has loaded, only what can't be wrong.
    static func menu(_ kind: LibraryEntry.Kind, _ entry: LibraryEntry?, loaded: Bool, released: Bool = true) -> [QuickAction] {
        guard loaded else { return [.share] }
        let lists = entry?.lists ?? []
        let queued = lists.contains(.watchlist)
        let started: Bool
        var items: [QuickAction] = []
        switch kind {
        case .movie:
            started = (entry?.watched ?? 0) > 0
            if started || released { items += [started ? .watchAgain : .watched, .rate] }
        case .tv:
            // Shows are logged by the episode, on their page.
            started = !lists.isDisjoint(with: [.watching, .watched, .paused])
            if started { items.append(.rate) }
        }
        // What you've started doesn't belong on the watchlist, but an old one can be cleared.
        if queued || !started { items.append(.watchlist(!queued)) }
        return items + [.favourite(!lists.contains(.favourites)), .share]
    }

    var title: String {
        switch self {
        case .watched: "Watched"
        case .watchAgain: "Watch again"
        case .rate: "Rate and note"
        case .watchlist(let on): on ? "Add to watchlist" : "Remove from watchlist"
        case .favourite(let on): on ? "Add to favourites" : "Remove from favourites"
        case .share: "Share"
        }
    }

    var symbol: String {
        switch self {
        case .watched: "checkmark"
        case .watchAgain: "arrow.clockwise"
        case .rate: "square.and.pencil"
        case .watchlist(let on): on ? "bookmark" : "bookmark.slash"
        case .favourite(let on): on ? "heart" : "heart.slash"
        case .share: "square.and.arrow.up"
        }
    }
}
