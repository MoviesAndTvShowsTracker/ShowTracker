import SwiftUI

/// Two or three views of the same thing, side by side in one pill.
struct HouseSegments<Value: Hashable>: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var space
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button {
                    guard !on else { return }
                    Haptics.tick()
                    withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { selection = option.value }
                } label: {
                    Text(option.title)
                        .houseText(.row)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? theme.onFill : theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background { if on { Capsule().fill(theme.fill).matchedGeometryEffect(id: "on", in: space) } }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
        .background(theme.soft, in: Capsule())
        // Four words share one line, so they stop growing before they run out of it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
