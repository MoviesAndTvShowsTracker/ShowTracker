import Foundation

/// Everything your diary says about one show. Episodes go by "season-episode".
struct ShowLog: Codable {
    var tracking: TrackingRecord?
    /// Ticked episodes. During a rewatch, only the ones seen this time round.
    var watched: Set<String> = []
    var plays: [String: Int] = [:]
    /// ISO dates, oldest first.
    var playDates: [String: [String]] = [:]
    /// 1 to 10, two per seat.
    var ratings: [String: Double] = [:]
    var notes: [String: String] = [:]
    /// The first watch, not rewatches.
    var watchedAt: [String: Date] = [:]
    var names: [String: String] = [:]
    var favourite = false
    var onWatchlist = false
    var rewatchNumber: Int?

    var isRewatching: Bool { tracking?.status == "rewatching" }
    /// Your rating for the whole show, in seats.
    var rating: Double { min(5, (tracking?.rating ?? 0) / 2) }

    init() {}

    init(state: TVUserState) {
        tracking = state.rewatch?.tracking ?? state.tracking
        favourite = state.favorited ?? false
        onWatchlist = state.watchlisted ?? false
        plays = state.rewatch?.playCounts ?? [:]
        playDates = state.rewatch?.playDates ?? [:]
        rewatchNumber = state.rewatch?.activeSession?.sessionNumber
        let docs = state.episodes ?? []
        for doc in docs {
            guard let key = doc.key else { continue }
            if let rating = doc.rating, rating > 0 { ratings[key] = rating }
            if let name = doc.episodeName, !name.isEmpty { names[key] = name }
            if let date = ISODate.parse(doc.watchedAt) { watchedAt[key] = date }
            if let note = doc.note.map(DiaryNote.trimmed), !note.isEmpty { notes[key] = note }
        }
        watched = Self.keys(isRewatching ? state.rewatch?.activeSession?.episodes ?? [] : docs)
    }

    static func keys(_ docs: [WatchedEpisodeDoc]) -> Set<String> { Set(docs.compactMap(\.key)) }
}

private extension WatchedEpisodeDoc {
    var key: String? {
        guard let seasonNumber, let episodeNumber else { return nil }
        return "\(seasonNumber)-\(episodeNumber)"
    }
}
