import SwiftUI

/// One tap and it's in the diary.
struct LogCheck: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    let done: Bool
    let label: String
    let large: Bool
    /// Logs it for two, so it shows two seats.
    let pair: Bool
    let action: () -> Void
    @State private var pops = 0

    init(done: Bool, label: String, large: Bool = false, pair: Bool = false, action: @escaping () -> Void) {
        self.done = done
        self.label = label
        self.large = large
        self.pair = pair
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if pair, !done {
                    // The button is the other room's colour, so its seats are too.
                    SeatPair(you: true, them: true, width: 16).environment(\.marqueeTheme, scheme == .dark ? .day : .night)
                } else {
                    Image(systemName: "checkmark").font(.system(size: large ? 22 : 16, weight: .bold)).foregroundStyle(ink)
                }
            }
                .frame(width: side, height: side)
                .background(done ? theme.seat : large ? theme.fill : .clear, in: Circle())
                .overlay { if !large, !done { Circle().strokeBorder(theme.muted.opacity(0.6), lineWidth: 1.8) } }
                .contentShape(Circle())
                .keyframeAnimator(initialValue: CGFloat(1), trigger: pops) { check, scale in
                    check.scaleEffect(scale)
                } keyframes: { _ in
                    MoveKeyframe(0.8)
                    SpringKeyframe(1, duration: 0.5, spring: Spring(response: 0.23, dampingRatio: 0.5))
                }
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityLabel(label)
        .onChange(of: done) { if done, !reduceMotion { pops += 1 } }
        .accessibilityAddTraits(done ? .isSelected : [])
    }

    private var side: CGFloat { large ? 56 : 44 }
    private var ink: Color { done ? .white : large ? theme.onFill : theme.muted }
}
