import SwiftUI

/// The seat, filled from its leading edge.
struct SeatShape: Shape {
    var fill: Double = 1

    var animatableData: Double {
        get { fill }
        set { fill = newValue }
    }

    /// 58 x 66 with a corner of 26: round enough to read as a cushion, not a button.
    static let aspect: CGFloat = 58.0 / 66
    static let cornerRatio: CGFloat = 26.0 / 58

    func path(in rect: CGRect) -> Path {
        let seat = Path(roundedRect: rect, cornerRadius: rect.width * Self.cornerRatio, style: .continuous)
        if fill >= 1 { return seat }
        if fill <= 0 { return Path() }
        var part = rect
        part.size.width *= fill
        return seat.intersection(Path(part))
    }
}

/// One seat: unlit underneath, lit on top.
struct SeatView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    let fill: Double

    var body: some View {
        ZStack {
            SeatShape().fill(theme.seatOff)
            SeatShape(fill: fill).fill(theme.seat)
            if contrast == .increased && fill < 1 {
                SeatShape().stroke(theme.muted, lineWidth: 1.5)
            }
        }
        .aspectRatio(SeatShape.aspect, contentMode: .fit)
        .flipsForRightToLeftLayoutDirection(true)
    }
}
