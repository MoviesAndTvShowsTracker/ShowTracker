import Foundation

enum LibraryList: String, Codable, Hashable, Sendable, CaseIterable {
    case watching, watchlist, watched, favourites, paused
}

/// One title in the diary, from GET /api/library. Short keys on the wire, because there can be thousands.
struct LibraryEntry: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case tv, movie }

    let kind: Kind
    let id: String
    let title: String
    let posterPath: String?
    let year: Int?
    /// 1 to 10.
    var rating: Int?
    var lists: Set<LibraryList>
    var activityAt: Date?
    /// Episodes seen, or times you've watched the film.
    var watched: Int?
    /// Episodes out so far. Shows only.
    var aired: Int?

    /// A film and a show can share an id.
    var key: String { Self.key(kind, id) }
    static func key(_ kind: Kind, _ id: String) -> String { "\(kind.rawValue)\(id)" }

    private enum CodingKeys: String, CodingKey {
        case kind = "k", id, title = "t", posterPath = "p", year = "y", rating = "r", lists = "l"
        case activityAt = "at", watched = "n", aired = "of"
    }
}

extension LibraryEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        posterPath = try c.decodeIfPresent(String.self, forKey: .posterPath)
        year = try c.decodeIfPresent(Int.self, forKey: .year)
        rating = try c.decodeIfPresent(Int.self, forKey: .rating)
        lists = Set((try c.decodeIfPresent([String].self, forKey: .lists) ?? []).compactMap(LibraryList.init))
        activityAt = ISODate.parse(try c.decodeIfPresent(String.self, forKey: .activityAt))
        watched = try c.decodeIfPresent(Int.self, forKey: .watched)
        aired = try c.decodeIfPresent(Int.self, forKey: .aired)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(posterPath, forKey: .posterPath)
        try c.encodeIfPresent(year, forKey: .year)
        try c.encodeIfPresent(rating, forKey: .rating)
        try c.encode(lists.map(\.rawValue).sorted(), forKey: .lists)
        try c.encodeIfPresent(activityAt.map(ISODate.string), forKey: .activityAt)
        try c.encodeIfPresent(watched, forKey: .watched)
        try c.encodeIfPresent(aired, forKey: .aired)
    }
}

struct LibraryResponse: Decodable, Sendable {
    let items: [LibraryEntry]
}
