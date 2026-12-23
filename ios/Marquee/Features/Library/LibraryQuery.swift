import Foundation

enum LibraryType: String, CaseIterable, Codable {
    case all = "All", films = "Films", shows = "Shows"
}

enum LibrarySort: String, CaseIterable, Codable {
    case recent = "Recent", colour = "Colour", year = "Year", rating = "Your rating", title = "A to Z"
}

extension LibraryList {
    var name: String { rawValue.capitalized }
    /// Only shows can be on the go or on hold.
    var showsOnly: Bool { self == .watching || self == .paused }
}

/// Which titles, in which order. Entries arrive newest first, and equal ones stay that way.
enum LibraryQuery {
    static func run(
        _ entries: [LibraryEntry], list: LibraryList, type: LibraryType, sort: LibrarySort, colours: [String: UInt32]
    ) -> [LibraryEntry] {
        let shown = entries.filter { entry in
            guard entry.lists.contains(list) else { return false }
            if list.showsOnly || type == .all { return true }
            return (entry.kind == .movie) == (type == .films)
        }
        switch sort {
        case .recent: return shown
        case .colour: return sorted(shown) { $0.posterPath.flatMap { colours[$0] }.map(PosterColour.sortKey) ?? .infinity }
        case .year: return sorted(shown) { -Double($0.year ?? 0) }
        case .rating: return sorted(shown) { -Double($0.rating ?? 0) }
        case .title: return sorted(shown) { titleKey($0.title) }
        }
    }

    static func counts(_ entries: [LibraryEntry]) -> [LibraryList: Int] {
        entries.reduce(into: [:]) { counts, entry in
            for list in entry.lists { counts[list, default: 0] += 1 }
        }
    }

    /// Works each key out once. Swift's sort keeps equal ones in order.
    private static func sorted<Key: Comparable>(_ entries: [LibraryEntry], by key: (LibraryEntry) -> Key) -> [LibraryEntry] {
        entries.map { (key($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// "The Élite" files under "elite".
    private static func titleKey(_ title: String) -> String {
        var key = Substring(title.utf8.allSatisfy { $0 < 128 } ? title.lowercased() : title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil))
        for article in ["the ", "an ", "a "] where key.hasPrefix(article) && key.count > article.count {
            key = key.dropFirst(article.count)
            break
        }
        return String(key)
    }
}
