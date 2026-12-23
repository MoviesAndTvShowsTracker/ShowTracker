import SwiftUI

/// The House button: a full pill. `soft` is for the second choice on a screen.
struct HousePillStyle: ButtonStyle {
    enum Kind { case fill, soft }

    @Environment(\.marqueeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var kind = Kind.fill
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .houseText(.row)
            .multilineTextAlignment(.center)
            .foregroundStyle(kind == .fill ? theme.onFill : theme.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
            .background(kind == .fill ? theme.fill : theme.soft, in: Capsule())
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(MarqueeMotion.press, value: configuration.isPressed)
    }
}
