import Foundation

/// You and the one person you watch with, as the server tells it.
struct Pair: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable { case none, waiting, on }

    var status = Status.none
    /// While you're waiting for someone to say yes.
    var code: String?
    var name: String?
    var shows: [PairShow] = []
    var news: [PairNews] = []
    /// Episodes that stayed in your diary because you'd rated or noted them.
    var kept: Int?

    /// One show's worth, so it can be said in a line.
    var firstNews: [PairNews] { news.filter { $0.tvId == news.first?.tvId } }
}

/// Where one of you is in a show.
struct PairPlace: Codable, Equatable, Sendable {
    /// Nil when there's nothing left to watch for now.
    var next: EpisodePointer?
    var rewatching = false
    /// "season-episode"
    var seen: [String] = []
    /// 1 to 10. Only for episodes you've watched too.
    var ratings: [String: Double]?

    /// How many episodes this one has seen past where the other has got to. Specials don't count.
    fileprivate func past(_ other: PairPlace) -> Int {
        let start = other.next ?? other.seen.compactMap(EpisodePointer.init(key:)).max { $0.isBefore($1) }
        return Set(seen).subtracting(other.seen).count { key in
            guard let episode = EpisodePointer(key: key), episode.season > 0 else { return false }
            return start.map { !episode.isBefore($0) } ?? true
        }
    }
}

struct PairShow: Codable, Equatable, Identifiable, Sendable {
    /// Who has said yes. Progress comes only once it's both.
    enum Sharing: String, Codable, Sendable { case both, me, them }

    var id: String { tvId }
    let tvId: String
    let title: String
    let poster: String?
    var sharing: Sharing?
    var mine: PairPlace?
    var theirs: PairPlace?

    var route: TitleRoute { .show(Int(tvId) ?? 0) }

    /// The same show with my side as this screen knows it, which can be newer than the server's.
    func seen(from mine: PairPlace) -> PairShow {
        var copy = self
        copy.mine = mine
        return copy
    }

    /// Episodes you've both watched.
    var together: Int { Set(mine?.seen ?? []).intersection(theirs?.seen ?? []).count }

    var standing: Standing {
        guard let mine, let theirs else { return .done }
        if mine.rewatching || theirs.rewatching { return .apart(them: !mine.rewatching) }
        if let next = mine.next, next.isSame(as: theirs.next) { return .step(next) }
        let them = theirs.past(mine), me = mine.past(theirs)
        if let my = mine.next, let their = theirs.next { return my.isBefore(their) ? .ahead(max(1, them)) : .behind(max(1, me)) }
        // Nothing next for one of you: finished, or it hasn't heard about a new season.
        return them > 0 ? .ahead(them) : me > 0 ? .behind(me) : .done
    }
}

/// How the two of you stand on one show.
enum Standing: Equatable {
    case step(EpisodePointer)
    /// They're this many episodes ahead of you.
    case ahead(Int)
    /// You're this many ahead of them.
    case behind(Int)
    /// Nothing left for either of you, for now.
    case done
    /// One of you is on a rewatch, so there's nothing to line up.
    case apart(them: Bool)
}

/// An episode they logged in your diary.
struct PairNews: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let tvId: String
    let title: String
    let season: Int
    let episode: Int
}

/// What an invite offers, before you say yes.
struct PairPreview: Decodable, Equatable, Sendable {
    let name: String
    let shows: [PairShow]
}

extension EpisodePointer {
    init?(key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        self.init(season: parts[0], episode: parts[1])
    }

    /// The same episode, whatever each of us calls it.
    func isSame(as other: EpisodePointer?) -> Bool { other.map { season == $0.season && episode == $0.episode } ?? false }
    func isBefore(_ other: EpisodePointer) -> Bool { (season, episode) < (other.season, other.episode) }
}

/// Everything the two-person screens say more than once.
enum PairWords {
    static func finding(_ standing: Standing, _ name: String) -> String {
        switch standing {
        case .step: "You're in step"
        case .ahead(let n): "\(name) is \(n) ahead"
        case .behind(let n): "You're \(n) ahead"
        case .done: "You're both up to date"
        case .apart(let them): them ? "\(name) is rewatching this" : "You're rewatching this"
        }
    }

    static func news(_ items: [PairNews], _ name: String) -> String {
        guard let first = items.first else { return "" }
        let what = items.count == 1 ? "\(first.title), S\(first.season) E\(first.episode)" : "\(items.count) episodes of \(first.title)"
        return "\(name) logged \(what) for you both"
    }

    static func shows(_ count: Int) -> String { count == 1 ? "1 show" : "\(count) shows" }

    /// "K7Q M2X", easier to read out.
    static func code(_ raw: String) -> String { "\(raw.prefix(3)) \(raw.dropFirst(3))" }

    /// What was typed or tapped, or nil when it can't be a code.
    static func cleanCode(_ raw: String) -> String? {
        let code = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        return code.wholeMatch(of: /[A-HJ-NP-Z2-9]{6}/) == nil ? nil : code
    }

    /// The server's own words when it said no; ours when nothing got there.
    static func failed(_ error: Error) -> String {
        if case APIError.server(let message, let status) = error, (400..<500).contains(status) { return message }
        return Outbox.neverLeft(error) ? "Logging for you both needs a signal. Nothing was saved." : "We couldn't check that saved. Look again in a moment."
    }
}
