import CoreGraphics
import Foundation

/// Where every seat in a curved room sits. The origin is the middle of the screen and up is negative.
struct AuditoriumMath: Sendable {
    struct Seat: Equatable, Sendable {
        let row: Int
        /// Degrees from straight up.
        let angle: Double
        let radius: Double

        var centre: CGPoint {
            let distance = radius + AuditoriumMath.rise, a = angle * .pi / 180
            return CGPoint(x: sin(a) * distance, y: -cos(a) * distance)
        }
    }

    enum Origin: Equatable, Sendable { case screen, shuffled(seed: UInt64) }

    static let seatSize = CGSize(width: 18, height: 21)
    static let corner: CGFloat = 8
    /// The whole room, with the screen at the bottom.
    static let bounds = CGRect(x: -215, y: -330, width: 430, height: 340)
    /// From a row's radius to the middle of its seats.
    private static let rise = 9.5
    private static let widest = 62.0

    let seats: [Seat]
    private let starts: [Int]

    init(rows: Int = 10) {
        var seats: [Seat] = [], starts: [Int] = []
        for row in 0..<rows {
            let radius = 60 + 27 * Double(row)
            let count = Int((radius * 2.1 / 24).rounded())
            starts.append(seats.count)
            for k in 0..<count {
                seats.append(Seat(row: row, angle: -Self.widest + 2 * Self.widest * Double(k) / Double(count - 1), radius: radius))
            }
        }
        self.seats = seats
        self.starts = starts + [seats.count]
    }

    /// The seat under a point, or nil in an aisle.
    func seat(at point: CGPoint) -> Int? {
        let distance = hypot(point.x, point.y) - Self.rise
        let row = Int(((distance - 60) / 27).rounded())
        guard point.y < 0, starts.indices.dropLast().contains(row) else { return nil }
        guard abs(distance - 60 - 27 * Double(row)) <= Self.seatSize.height / 2 else { return nil }
        let count = starts[row + 1] - starts[row]
        let angle = atan2(point.x, -point.y) * 180 / .pi
        let k = Int(((angle + Self.widest) / (2 * Self.widest) * Double(count - 1)).rounded())
        return (0..<count).contains(k) ? starts[row] + k : nil
    }

    /// The order seats light in. Seats are already stored from the screen backwards.
    func order(from origin: Origin) -> [Int] {
        switch origin {
        case .screen: return Array(seats.indices)
        case .shuffled(let seed):
            var random = Dice(state: seed)
            return seats.indices.shuffled(using: &random)
        }
    }

    /// The same shuffle every time, so the room looks the same when you come back to it.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}
