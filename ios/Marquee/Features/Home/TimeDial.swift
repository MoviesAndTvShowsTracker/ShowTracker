import SwiftUI

/// How long have you got? Slide it, or tap anywhere along it.
struct TimeDial: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Binding var minutes: Int
    /// Where the finger is, so the knob stays under it between steps.
    @State private var held: Double?

    init(minutes: Binding<Int>) {
        _minutes = minutes
    }

    private static let height: CGFloat = 46
    private static let knob: CGFloat = 38
    private static let span = Double(TonightPicker.range.upperBound - TonightPicker.range.lowerBound)

    private var share: Double {
        held ?? Double(minutes - TonightPicker.range.lowerBound) / Self.span
    }

    var body: some View {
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
            .gesture(SidewaysPan { x, ended in
                slide(to: x, travel: travel, ended: ended)
            })
            .onTapGesture { slide(to: $0.x, travel: travel, ended: true) }
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time you have")
        .accessibilityValue(TonightPicker.label(minutes))
        .accessibilityAdjustableAction { move in
            switch move {
            case .increment: set(minutes + TonightPicker.step)
            case .decrement: set(minutes - TonightPicker.step)
            @unknown default: break
            }
        }
    }

    private func slide(to x: CGFloat, travel: CGFloat, ended: Bool) {
        let raw = (x - Self.height / 2) / travel
        let share = min(1, max(0, direction == .rightToLeft ? 1 - raw : raw))
        set(TonightPicker.range.lowerBound + Int((share * Self.span / Double(TonightPicker.step)).rounded()) * TonightPicker.step)
        if ended {
            withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { held = nil }
        } else {
            held = share
        }
    }

    private func set(_ value: Int) {
        let value = min(TonightPicker.range.upperBound, max(TonightPicker.range.lowerBound, value))
        guard value != minutes else { return }
        minutes = value
        Haptics.tick()
    }
}

/// Starts only when the finger moves sideways, so the page underneath still scrolls.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let onMove: (_ x: CGFloat, _ ended: Bool) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let x = context.converter.localLocation.x
        switch recognizer.state {
        case .began, .changed: onMove(x, false)
        case .ended, .cancelled, .failed: onMove(x, true)
        default: break
        }
    }
}

#Preview {
    @Previewable @State var minutes = 60
    TimeDial(minutes: $minutes).padding().marqueeTheme()
}
