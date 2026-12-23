import SwiftUI

/// Two seats. Red is whoever holds the phone, the other is who they watch with.
/// When both are lit they close up into one.
struct SeatPair: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let you: Bool
    let them: Bool
    /// One seat's width. The rest follows from it.
    var width: CGFloat = 17
    var axis = Axis.horizontal

    private var both: Bool { you && them }
    private var height: CGFloat { width / SeatShape.aspect }
    private var gap: CGFloat { width * (axis == .vertical ? 0.36 : 0.3) }

    var body: some View {
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
        layout {
            seat(first: true, colour: you ? theme.seat : theme.seatOff, lit: you)
            seat(first: false, colour: them ? theme.fill : theme.seatOff, lit: them)
        }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.seat, value: [you, them])
        .accessibilityHidden(true)
    }

    private func seat(first: Bool, colour: Color, lit: Bool) -> some View {
        let shape = corners(first: first)
        // Half a point apart when joined, so there's no seam and no overlap.
        let shift = both ? (gap / 2 - 0.5) * (first ? 1 : -1) : 0
        return shape.fill(colour)
            .overlay { if contrast == .increased, !lit { shape.stroke(theme.muted, lineWidth: 1.5) } }
            .frame(width: width, height: height)
            .offset(x: axis == .horizontal ? shift : 0, y: axis == .vertical ? shift : 0)
    }

    /// Round all over, until the sides that meet go square.
    private func corners(first: Bool) -> UnevenRoundedRectangle {
        let round = width * SeatShape.cornerRatio, inner = both ? min(3, width * 0.1) : round
        let (start, end) = first ? (round, inner) : (inner, round)
        return axis == .horizontal
            ? UnevenRoundedRectangle(topLeadingRadius: start, bottomLeadingRadius: start, bottomTrailingRadius: end, topTrailingRadius: end, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: start, bottomLeadingRadius: end, bottomTrailingRadius: end, topTrailingRadius: start, style: .continuous)
    }
}

/// The pair, large, at the top of a sheet. The empty seat is taken once the sheet is up.
struct SeatPairHero: View {
    @State private var settled = false
    let you: Bool
    let them: Bool

    var body: some View {
        SeatPair(you: you && (settled || !them), them: them && (settled || !you), width: 74)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 22)
            .task {
                guard !settled else { return }
                try? await Task.sleep(for: .milliseconds(380))
                settled = true
                if you, them { Haptics.thud() }
            }
    }
}

#Preview {
    VStack(spacing: 30) {
        SeatPair(you: true, them: false)
        SeatPair(you: true, them: true)
        SeatPair(you: false, them: true, width: 42)
        SeatPair(you: true, them: true, width: 74)
        SeatPair(you: true, them: true, width: 22, axis: .vertical)
    }
    .marqueeTheme()
}
