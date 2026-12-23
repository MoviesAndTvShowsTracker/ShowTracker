import SwiftUI

/// A number you slide. The knob stays under your finger and lands on whole steps.
struct HouseDial: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let label: String
    let spoken: (Int) -> String
    /// Where the finger is, so the knob stays under it between steps.
    @State private var held: Double?

    init(value: Binding<Int>, range: ClosedRange<Int>, step: Int, label: String, spoken: @escaping (Int) -> String) {
        _value = value
        (self.range, self.step, self.label, self.spoken) = (range, step, label, spoken)
    }

    private static let height: CGFloat = 46
    private static let knob: CGFloat = 38
    private var span: Double { Double(range.upperBound - range.lowerBound) }

    var body: some View {
        let share = held ?? Double(value - range.lowerBound) / span
        GeometryReader { geo in
            let travel = max(1, geo.size.width - Self.height)
            ZStack(alignment: .leading) {
                Capsule().fill(theme.seatOff)
                Capsule().fill(theme.seat).frame(width: Self.height + travel * share)
                Circle().fill(.white)
                    .frame(width: Self.knob, height: Self.knob)
                    .offset(x: (Self.height - Self.knob) / 2 + travel * share)
            }
            .contentShape(Capsule())
            .gesture(SidewaysPan { slide(to: $0.x, travel: travel, ended: $0.ended) })
            .onTapGesture { slide(to: $0.x, travel: travel, ended: true) }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spoken(value))
        .accessibilityAdjustableAction { move in
            switch move {
            case .increment: set(value + step)
            case .decrement: set(value - step)
            @unknown default: break
            }
        }
    }

    private func slide(to x: CGFloat, travel: CGFloat, ended: Bool) {
        let raw = (x - Self.height / 2) / travel
        let share = min(1, max(0, direction == .rightToLeft ? 1 - raw : raw))
        set(range.lowerBound + Int((share * span / Double(step)).rounded()) * step)
        if ended {
            withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { held = nil }
        } else {
            held = share
        }
    }

    private func set(_ new: Int) {
        let new = min(range.upperBound, max(range.lowerBound, new))
        guard new != value else { return }
        value = new
        Haptics.tick()
    }
}
