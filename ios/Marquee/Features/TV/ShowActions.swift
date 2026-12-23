import Foundation

/// Everything the show page's "…" sheet can do.
enum ShowAction: Hashable {
    case markSeason(Int), unmarkSeason(Int), markShow, startRewatch, cancelRewatch, pause, resume
    /// The state it moves to.
    case favourite(Bool), watchlist(Bool)
    case share

    var title: String {
        switch self {
        case .markSeason(let n): n == 0 ? "Mark the specials watched" : "Mark season \(n) watched"
        case .unmarkSeason(let n): n == 0 ? "Take the specials back" : "Take season \(n) back"
        case .markShow: "Mark the whole show watched"
        case .startRewatch: "Start a rewatch"
        case .cancelRewatch: "Stop this rewatch"
        case .pause: "Pause this show"
        case .resume: "Pick it back up"
        case .favourite(let on): on ? "Add to favourites" : "Remove from favourites"
        case .watchlist(let on): on ? "Add to watchlist" : "Remove from watchlist"
        case .share: "Share"
        }
    }

    var symbol: String {
        switch self {
        case .markSeason: "checkmark"
        case .unmarkSeason: "arrow.uturn.backward"
        case .markShow: "checkmark.rectangle.stack"
        case .startRewatch: "arrow.clockwise"
        case .cancelRewatch: "xmark"
        case .pause: "pause"
        case .resume: "play"
        case .favourite(let on): on ? "heart" : "heart.slash"
        case .watchlist(let on): on ? "bookmark" : "bookmark.slash"
        case .share: "square.and.arrow.up"
        }
    }
}
