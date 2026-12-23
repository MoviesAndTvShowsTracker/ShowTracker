import SwiftUI

/// A number on its way somewhere. Ask it where it is at any moment, so a finger can catch it mid-flight and it can
/// change its mind without a jump.
struct Glide {
    private var spring: Spring
    private var from: Double
    private var speed = 0.0
    private var start = -Double.infinity
    private(set) var target: Double

    private static let settle = Spring(response: 0.36, dampingRatio: 0.78)

    init(_ value: Double) {
        from = value
        target = value
        spring = Self.settle
    }

    func value(at time: TimeInterval) -> Double {
        let gone = time - start
        guard gone < 4 else { return target }
        return from + spring.value(target: target - from, initialVelocity: speed, time: max(0, gone))
    }

    func velocity(at time: TimeInterval) -> Double {
        let gone = time - start
        guard gone < 4 else { return 0 }
        return spring.velocity(target: target - from, initialVelocity: speed, time: max(0, gone))
    }

    func isResting(at time: TimeInterval) -> Bool {
        abs(value(at: time) - target) < 0.002 && abs(velocity(at: time)) < 0.02
    }

    /// `velocity` is the finger's, in units a second. Without one it keeps the speed it has.
    mutating func move(to new: Double, at time: TimeInterval, velocity: Double? = nil, spring: Spring? = nil) {
        (from, speed) = (value(at: time), velocity ?? self.velocity(at: time))
        self.spring = spring ?? Self.settle
        target = new
        start = time
    }

    /// Exactly here, under the finger.
    mutating func hold(_ value: Double) {
        (from, target, speed, start) = (value, value, 0, -.infinity)
    }

    /// The whole number a flick should come to rest on.
    static func landing(from value: Double, velocity: Double, in range: ClosedRange<Int>) -> Int {
        let place = (value + velocity * 0.2).rounded()
        return Int(min(max(place, Double(range.lowerBound)), Double(range.upperBound)))
    }
}
