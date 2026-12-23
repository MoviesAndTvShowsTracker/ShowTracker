import SwiftUI

/// Rate by sliding along a curved row of five seats. Seats fill in halves.
struct SeatFan: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Binding var rating: Double
    /// Goes up each time a seat becomes the last lit one, so only that seat drops.
    @State private var drops = [0, 0, 0, 0, 0]

    init(rating: Binding<Double>) {
        _rating = rating
    }

    /// Drawn in a 320 x 168 box, turning about a point just below it.
    private static let box = CGSize(width: 320, height: 168)
    private static let pivot = CGPoint(x: 160, y: 172)
    private static let seat = CGSize(width: 58, height: 66)
    private static let middleRadius: CGFloat = 96 + 33

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                seats(scale: geo.size.width / Self.box.width)
            }
            .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
            .frame(maxWidth: 400)
            Text(SeatScale.word(rating))
                .houseText(.heading)
                .foregroundStyle(rating > 0 ? theme.ink : theme.muted)
                .contentTransition(reduceMotion ? .opacity : .interpolate)
                .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.press, value: rating)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(rating > 0 ? "\(SeatScale.spoken(rating)), \(SeatScale.word(rating))" : "Not rated")
        .accessibilityAdjustableAction { step in
            switch step {
            case .increment: set(min(5, rating + 0.5))
            case .decrement: set(max(0, rating - 0.5))
            @unknown default: break
            }
        }
    }

    private func seats(scale: CGFloat) -> some View {
        let mirror: Double = direction == .rightToLeft ? -1 : 1
        return ZStack {
            ForEach(0..<5, id: \.self) { index in
                let angle = SeatScale.angles[index] * mirror
                let radians = angle * .pi / 180
                SeatView(fill: SeatScale.fill(seat: index, rating: rating))
                    .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.press, value: rating)
                    .scaleEffect(x: mirror)
                    .frame(width: Self.seat.width * scale, height: Self.seat.height * scale)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: drops[index]) { seat, drop in
                        seat.offset(y: drop * scale)
                    } keyframes: { _ in
                        MoveKeyframe(9)
                        SpringKeyframe(0, duration: 0.5, spring: Spring(response: 0.23, dampingRatio: 0.5))
                    }
                    .rotationEffect(.degrees(angle))
                    .position(
                        x: (Self.pivot.x + Self.middleRadius * sin(radians)) * scale,
                        y: (Self.pivot.y - Self.middleRadius * cos(radians)) * scale
                    )
            }
            Text(rating > 0 ? rating.formatted() : "")
                .houseText(.title)
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .position(x: Self.pivot.x * scale, y: 138 * scale)
        }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { touch in
                    let x = (touch.location.x / scale - Self.pivot.x) * mirror
                    let y = Self.pivot.y - touch.location.y / scale
                    // Around the number itself the angle jumps about, so leave it alone.
                    guard hypot(x, y) > 48 else { return }
                    set(SeatScale.rating(atAngle: atan2(x, y) * 180 / .pi))
                }
        )
    }

    private func set(_ value: Double) {
        guard value != rating else { return }
        let last = Int(value.rounded(.up)) - 1
        if last >= 0 && !reduceMotion { drops[last] += 1 }
        rating = value
        Haptics.tick()
    }
}

#Preview {
    @Previewable @State var rating = 3.5
    SeatFan(rating: $rating).padding().marqueeTheme()
}
