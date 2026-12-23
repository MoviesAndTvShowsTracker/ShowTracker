import Foundation

/// One thing you logged: a film, or an episode of a show.
struct DiaryActivityItem: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let kind: String
    var mediaId: String?
    var title: String?
    var posterPath: String?
    var subtitle: String?
    var isRewatch: Bool?
    var watchedAt: String?
    /// Out of 10, as the server keeps it.
    var rating: Double?
    var note: String?
    var seasonNumber: Int?
    var episodeNumber: Int?
    var episodeName: String?

    var isFilm: Bool { kind == "film" }
    var date: Date? { ISODate.parse(watchedAt) }
    var stars: Double { max(0, rating ?? 0) / 2 }
    var noteText: String { DiaryNote.trimmed(note ?? "") }
    var route: TitleRoute? { mediaId.flatMap(Int.init).map { isFilm ? .film($0) : .show($0) } }
    /// Rewatched episodes only keep their date.
    var canEdit: Bool { isFilm || (isRewatch != true && seasonNumber != nil && episodeNumber != nil) }

    /// "S2 E3 Bit by a Dead Bee", or "Film".
    var line: String {
        var line = "Film"
        if !isFilm {
            if let seasonNumber, let episodeNumber {
                line = ["S\(seasonNumber) E\(episodeNumber)", episodeName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
            } else {
                line = subtitle ?? "Episode"
            }
        }
        return isRewatch == true ? line + ", again" : line
    }
}

struct DiaryActivityResponse: Decodable, Sendable {
    let items: [DiaryActivityItem]?
}
