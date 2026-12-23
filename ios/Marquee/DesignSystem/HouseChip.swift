import SwiftUI

/// One choice in a row of them.
struct HouseChip: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let on: Bool
    let action: () -> Void

    init(_ title: String, on: Bool, action: @escaping () -> Void) {
        self.title = title
        self.on = on
        self.action = action
    }

    var body: some View {
        Button {
            guard !on else { return }
            Haptics.tick()
            action()
        } label: {
            Text(title)
                .houseText(.caption)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(on ? theme.onFill : theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(on ? theme.fill : theme.soft, in: Capsule())
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
