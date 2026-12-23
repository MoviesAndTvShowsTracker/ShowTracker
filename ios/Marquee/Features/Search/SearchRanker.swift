import Foundation

/// Decides what goes first. Spaces, accents, capitals and punctuation don't count.
enum SearchRanker {
    static func top(_ results: [MediaItem], query: String, library: Set<String>) -> MediaItem? {
        rank(results, query: query, library: library).first
    }

    /// Closest name first, then yours, then the order they came in.
    static func rank(_ results: [MediaItem], query: String, library: Set<String>) -> [MediaItem] {
        let wanted = joined(query)
        return results.enumerated()
            .map { (score: score($1.displayTitle, wanted), mine: library.contains($1.key), index: $0, item: $1) }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                if $0.mine != $1.mine { return $0.mine }
                return $0.index < $1.index
            }
            .map(\.item)
    }

    /// People with a name that starts with what you typed: first, middle or last.
    static func people(_ results: [MediaItem], query: String) -> [MediaItem] {
        matching(rank(results.filter(\.isPerson), query: query, library: []), query: query)
    }

    /// Your own titles, straight from the phone.
    static func library(_ entries: [LibraryEntry], query: String) -> [MediaItem] {
        let wanted = joined(query)
        guard !wanted.isEmpty else { return [] }
        let found = entries.filter { score($0.title, wanted) >= wordStart }.map(MediaItem.init(entry:))
        return Array(rank(found, query: query, library: []).prefix(12))
    }

    static func matching(_ results: [MediaItem], query: String) -> [MediaItem] {
        let wanted = joined(query)
        return results.filter { score($0.displayTitle, wanted) >= wordStart }
    }

    private static let wordStart = 2

    private static func score(_ title: String, _ wanted: String) -> Int {
        guard !wanted.isEmpty else { return 0 }
        let words = words(title)
        let whole = words.joined()
        if whole == wanted { return 4 }
        if let first = words.first, ["the", "a", "an"].contains(first), words.dropFirst().joined() == wanted { return 4 }
        if whole.hasPrefix(wanted) { return 3 }
        if words.indices.dropFirst().contains(where: { words[$0...].joined().hasPrefix(wanted) }) { return wordStart }
        return whole.contains(wanted) ? 1 : 0
    }

    private static func joined(_ text: String) -> String { words(text).joined() }

    private static func words(_ text: String) -> [Substring] {
        let plain = text.utf8.allSatisfy { $0 < 128 } ? text.lowercased() : text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        // "Grey's" is one word, not two.
        return plain.filter { $0 != "'" && $0 != "’" }.split { !$0.isLetter && !$0.isNumber }
    }
}

extension MediaItem {
    var isPerson: Bool { media_type == "person" }
    /// Matches `LibraryEntry.key`. A film, a show and a person can share an id.
    var key: String { isPerson ? "person\(id)" : LibraryEntry.key(kind == .tv ? .tv : .movie, String(id)) }

    init(entry: LibraryEntry) {
        let film = entry.kind == .movie, year = entry.year.map(String.init)
        self.init(id: Int(entry.id) ?? 0, title: film ? entry.title : nil, name: film ? nil : entry.title, overview: nil, poster_path: entry.posterPath,
                  backdrop_path: nil, release_date: film ? year : nil, first_air_date: film ? nil : year, vote_average: nil,
                  media_type: entry.kind.rawValue, genre_ids: nil)
    }
}
