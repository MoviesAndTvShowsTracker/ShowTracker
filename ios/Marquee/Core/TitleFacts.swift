import Foundation

enum MediaMetaLine {
    /// 173 → "2h 53m", 45 → "45m", 120 → "2h"
    static func formatRuntime(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        let hours = clamped / 60
        let mins = clamped % 60
        if hours > 0, mins > 0 { return "\(hours)h \(mins)m" }
        if hours > 0 { return "\(hours)h" }
        return "\(mins)m"
    }
}

struct CreditPersonRef: Identifiable, Hashable {
    let id: Int
    let name: String

    /// People credited with any of these jobs, each once, in the order they're billed.
    static func unique(_ crew: [CrewMember], jobs: Set<String>, limit: Int) -> [CreditPersonRef] {
        var seen = Set<Int>()
        var people: [CreditPersonRef] = []
        for member in crew where people.count < limit {
            guard jobs.contains(member.job ?? ""), let name = member.name, !name.isEmpty, seen.insert(member.id).inserted else { continue }
            people.append(CreditPersonRef(id: member.id, name: name))
        }
        return people
    }
}
