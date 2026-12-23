import Foundation

/// A place in the app that a widget, an alert or a link can open: `marquee://show/1396`.
enum DeepLink: Equatable {
    case home, library(LibraryList?), diary, search, you, stats, show(Int), film(Int)
    /// Someone's invite to watch with them.
    case with(String)

    init?(url: URL) {
        guard url.scheme == "marquee" else { return nil }
        let detail = url.pathComponents.dropFirst().first
        switch url.host() {
        case "home": self = .home
        case "library": self = .library(detail.flatMap(LibraryList.init(rawValue:)))
        case "diary": self = .diary
        case "search": self = .search
        case "you": self = .you
        case "stats": self = .stats
        case "show":
            guard let id = Self.titleID(detail) else { return nil }
            self = .show(id)
        case "film":
            guard let id = Self.titleID(detail) else { return nil }
            self = .film(id)
        case "with":
            guard let code = detail.flatMap(PairWords.cleanCode) else { return nil }
            self = .with(code)
        default: return nil
        }
    }

    /// What a new-episode alert carries.
    init?(alert userInfo: [AnyHashable: Any]) {
        guard let id = Self.titleID(userInfo["tvId"].map { "\($0)" }) else { return nil }
        self = .show(id)
    }

    private static func titleID(_ raw: String?) -> Int? {
        raw.flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
    }
}
