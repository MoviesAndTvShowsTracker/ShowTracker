import CoreGraphics

/// The logo (spec section 4): seats curved round a screen, drawn in 120-unit coordinates.
/// Shared with `ios/Brand/scripts/export-house-assets.swift`, so keep it free of SwiftUI.
enum HouseMarkGeometry {
    struct Seat: Sendable {
        let isOuter: Bool
        let angle: Double
        /// When it lights: 0 is the middle of the inner row, 4 the ends of the outer row.
        let step: Int

        var path: CGPath {
            let rect = isOuter
                ? CGRect(x: -15.5, y: -92, width: 31, height: 36)
                : CGRect(x: -12.5, y: -49.5, width: 25, height: 29)
            let corner: CGFloat = isOuter ? 14.3 : 11.5
            var turn = CGAffineTransform(translationX: 60, y: 99).rotated(by: angle * .pi / 180)
            return CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: &turn)
        }
    }

    static let seats: [Seat] = [
        Seat(isOuter: false, angle: 0, step: 0),
        Seat(isOuter: false, angle: -54, step: 1),
        Seat(isOuter: false, angle: 54, step: 1),
        Seat(isOuter: true, angle: 0, step: 2),
        Seat(isOuter: true, angle: -31, step: 3),
        Seat(isOuter: true, angle: 31, step: 3),
        Seat(isOuter: true, angle: -62, step: 4),
        Seat(isOuter: true, angle: 62, step: 4),
    ]

    static let screen = CGRect(x: 41, y: 93, width: 38, height: 11)
    static var screenPath: CGPath { CGPath(roundedRect: screen, cornerWidth: 5.5, cornerHeight: 5.5, transform: nil) }

    /// The rows are wider than the 120-unit square; this is all of the drawing with a hair of room.
    static let bounds = CGRect(x: -30, y: 5.5, width: 180, height: 100)

    /// Steps overlap by half, so light spreads instead of stepping.
    static func brightness(of seat: Seat, lit: Double) -> Double {
        min(max((lit * 6 - Double(seat.step)) / 2, 0), 1)
    }
}
