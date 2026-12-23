import Foundation

/// What a screen shows while it loads, refreshes or fails (spec section 10).
enum ScreenState: Equatable {
    case waiting(slow: Bool)
    case ready
    /// Keep what's there, with one line on top.
    case stale(String)
    case failed(String)

    static let slowAfter: TimeInterval = 4

    static func resolve(hasData: Bool, loading: Bool, waited: TimeInterval, error: String?) -> ScreenState {
        if hasData { return error == nil || loading ? .ready : .stale("Couldn't refresh. Pull to try again.") }
        if loading { return .waiting(slow: waited >= slowAfter) }
        if let error { return .failed(error) }
        return .ready
    }
}
