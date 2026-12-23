import SwiftUI

/// Small posters to large, in five steps. Floats over the wall.
struct ZoomSlider: View {
    @Environment(\.marqueeTheme) private var theme
    @Binding var zoom: WallZoom

    var body: some View {
        HStack(spacing: 12) {
            tile(width: 9, height: 13)
            Slider(
                value: Binding(get: { Double(zoom.step) }, set: { move(to: $0) }),
                in: 0...Double(WallZoom.allCases.count - 1), step: 1
            )
            .tint(theme.fill)
            .accessibilityLabel("Poster size")
            .accessibilityValue("\(zoom.rawValue) across")
            tile(width: 16, height: 24)
        }
        .padding(.horizontal, 18)
        .frame(width: 270, height: 48)
        .glassEffect(.regular, in: .capsule)
    }

    private func tile(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(theme.fill).frame(width: width, height: height).accessibilityHidden(true)
    }

    private func move(to value: Double) {
        let next = WallZoom.at(step: Int(value.rounded()))
        guard next != zoom else { return }
        Haptics.tick()
        zoom = next
    }
}
