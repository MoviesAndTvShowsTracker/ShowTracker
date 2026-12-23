import Foundation

/// Fast sliding would blur ticks into a buzz, so allow one every 30 ms.
struct TickLimiter {
    private var last: TimeInterval?

    mutating func allow(at time: TimeInterval) -> Bool {
        if let last, time - last < 0.030 { return false }
        last = time
        return true
    }
}
