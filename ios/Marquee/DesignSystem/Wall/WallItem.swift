import Foundation

struct WallItem: Hashable, Sendable {
    let id: String
    let title: String
    let posterPath: String?
    /// How far through a show, 0 to 1. Drawn at 3 and 2 across only.
    let progress: Double?
    /// What VoiceOver reads.
    let spoken: String
}
