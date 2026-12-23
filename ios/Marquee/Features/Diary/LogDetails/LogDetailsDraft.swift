import Foundation

/// What the log sheet edits: when, a rating and a note.
struct LogDetailsDraft: Equatable, Sendable {
    var day: WatchDay = .today
    /// Out of 5; nil when nothing was chosen.
    var rating: Double?
    var note: String = ""

    /// What to send: nil when it wasn't touched, 0 when it was cleared.
    func ratingChange(from old: Double?) -> Double? {
        let was = old ?? 0, now = rating ?? 0
        return abs(now - was) > 0.01 ? now : nil
    }

    func hasNewWriting(since start: LogDetailsDraft) -> Bool {
        let now = DiaryNote.trimmed(note)
        return !now.isEmpty && now != DiaryNote.trimmed(start.note)
    }
}

/// What is being logged, shown at the top of the sheet so it's clear what you're saving.
struct LogDetailsSubject: Equatable, Sendable {
    let title: String
    let subtitle: String?
    let posterPath: String?
}
