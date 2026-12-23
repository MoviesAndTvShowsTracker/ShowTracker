import Foundation

/// What a rating in seats means: half steps from 0 to 5.
enum SeatScale {
    static let angles: [Double] = [-62, -31, 0, 31, 62]

    private static let words = [
        "Tap a seat", "Walked out", "Not for me", "Not for me", "It was fine", "It was fine",
        "Liked it", "Liked it", "Loved it", "Loved it", "A favourite",
    ]

    static func word(_ rating: Double) -> String {
        words[min(max(Int((rating * 2).rounded()), 0), 10)]
    }

    /// Straight up is 0 degrees, clockwise is positive. Well off the left edge clears the rating.
    static func rating(atAngle degrees: Double) -> Double {
        guard degrees >= -85 else { return 0 }
        let half = ((degrees + 77.5) / 15.5).rounded(.down) + 1
        return min(max(half / 2, 0.5), 5)
    }

    /// How full one seat is, 0 to 1.
    static func fill(seat index: Int, rating: Double) -> Double {
        min(max(rating - Double(index), 0), 1)
    }

    static func spoken(_ rating: Double) -> String {
        guard rating > 0 else { return "Not rated" }
        let whole = Int(rating)
        let half = rating - Double(whole) >= 0.5
        let amount = whole == 0 ? "half" : half ? "\(whole) and a half" : "\(whole)"
        return "Rated \(amount) out of 5"
    }
}
