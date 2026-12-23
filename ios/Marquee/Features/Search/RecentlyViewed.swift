import Foundation

/// A title opened from Search, newest first.
struct RecentlyViewed: Codable, Identifiable, Hashable {
    let id: Int
    let kind: String
    let title: String
    let poster: String?

    var mediaKind: MediaKind { kind == "tv" ? .tv : .movie }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.kind == b.kind }
    func hash(into h: inout Hasher) { h.combine(id); h.combine(kind) }

    private static let key = "search.recentlyViewed"

    static func load() -> [RecentlyViewed] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([RecentlyViewed].self, from: data)) ?? []
    }

    static func save(_ items: [RecentlyViewed]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: key)
    }
}
