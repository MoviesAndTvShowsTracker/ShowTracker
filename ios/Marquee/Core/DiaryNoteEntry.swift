import Foundation

/// One note in "Your notes": a film or episode log with the note you wrote.
struct DiaryNoteEntry: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let kind: String
    let mediaId: String
    let title: String
    let posterPath: String?
    let subtitle: String?
    let watchedAt: String?
    let note: String
    let rating: Double?

    var date: Date? { ISODate.parse(watchedAt) }
    var isFilm: Bool { kind == "film" }
    var stars: Double { (rating ?? 0) > 0 ? (rating ?? 0) / 2 : 0 }
}

struct DiaryNotesResponse: Decodable, Sendable {
    let success: Bool?
    let notes: [DiaryNoteEntry]?
}
