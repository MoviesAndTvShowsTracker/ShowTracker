import Foundation

/// Someone's films and shows, and how many of them you've seen.
enum PersonCreditsProcessor {
    struct Work: Equatable {
        /// What you've seen, then the best known, then what isn't out yet.
        var credits: [PersonCredit]
        var seen: Int
        var total: Int
    }

    private static let selfRoles: Set<String> = ["self", "himself", "herself", "themself", "themselves"]

    /// `department` is what they're known for, so a composer's page is their music, not only their cameos.
    static func work(cast: [PersonCredit], crew: [PersonCredit], department: String?, films: Set<Int>, shows: Set<Int>, today: String) -> Work {
        let made = crew.filter { $0.job == "Director" || $0.job == "Creator" || ($0.department == department && department != nil) }
        var found = Set<String>()
        // Sorted once by a plain key, so a 300-credit career stays quick.
        let ranked = (cast + made)
            .filter { !$0.isAdult && !isAppearance($0.character) && found.insert("\($0.kind)-\($0.id)").inserted }
            .map { credit in
                let out = !credit.dateKey.isEmpty && credit.dateKey <= today
                let seen = credit.kind == .movie ? films.contains(credit.id) : shows.contains(credit.id)
                return (credit: credit, out: out || seen, seen: seen)
            }
            .sorted { a, b in
                if a.seen != b.seen { return a.seen }
                if a.out != b.out { return a.out }
                if (a.credit.poster_path == nil) != (b.credit.poster_path == nil) { return a.credit.poster_path != nil }
                let (av, bv) = (a.credit.vote_count ?? 0, b.credit.vote_count ?? 0)
                if av != bv { return av > bv }
                return a.credit.dateKey > b.credit.dateKey
            }
        return Work(credits: ranked.map(\.credit), seen: ranked.count { $0.seen }, total: ranked.count { $0.out })
    }

    static func line(seen: Int, total: Int) -> String {
        if seen == 0 { return "None of these yet. Pick one for tonight." }
        if seen == total { return "You've seen everything here." }
        return "You've seen \(seen) of the \(total) films and shows here."
    }

    /// "Actor, born 7 March 1983 in Los Angeles". Empty when we know nothing worth saying.
    static func about(role: String?, born: String?, died: String?, place: String?, locale: Locale = .current) -> String {
        guard let role else { return "" }
        guard let born, born.count >= 4 else { return role }
        if let died, died.count >= 4 { return "\(role), \(born.prefix(4)) to \(died.prefix(4))" }
        guard let day = HomeFeedLogic.day(born, .current) else { return "\(role), born \(born.prefix(4))" }
        let city = place?.split(separator: ",").first.map(String.init)
        return "\(role), born \(day.formatted(.dateTime.day().month(.wide).year().locale(locale)))" + (city.map { " in \($0)" } ?? "")
    }

    /// Talk-show / archival “Self”, “Self - Guest”, “Himself”, etc.
    private static func isAppearance(_ character: String?) -> Bool {
        guard let raw = character?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return false
        }
        let lower = raw.lowercased()
        // Split billing aliases: "Self / Host"
        let parts = lower
            .split(whereSeparator: { $0 == "/" || $0 == "|" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        for part in parts {
            let head = part.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true)
                .first
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? part
            if selfRoles.contains(head) || selfRoles.contains(part) { return true }
            if part.hasPrefix("self ") || part.hasPrefix("self-") { return true }
            if part.contains("guest") && (part.contains("self") || part == "guest") { return true }
        }
        return false
    }
}
