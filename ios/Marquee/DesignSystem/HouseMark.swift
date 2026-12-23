import SwiftUI

/// The logo. `lit` from 0 to 1 lights the seats from the middle outwards.
struct HouseMark: View, Animatable {
    struct Palette {
        let outer: Color
        let inner: Color
        let unlit: Color

        static let day = Palette(outer: Color(hex: 0x6B1230), inner: Color(hex: 0xD8412F), unlit: Color(hex: 0xF5DFDC))
        static let night = Palette(outer: Color(hex: 0xFFB8A0), inner: Color(hex: 0xFF5C43), unlit: Color(hex: 0x54202E))
    }

    @Environment(\.colorScheme) private var colorScheme
    /// Side of the square the logo is drawn in. The rows reach past it on both sides.
    let size: CGFloat
    var lit: Double
    var palette: Palette?

    init(size: CGFloat, lit: Double = 1, palette: Palette? = nil) {
        self.size = size
        self.lit = lit
        self.palette = palette
    }

    nonisolated var animatableData: Double {
        get { lit }
        set { lit = newValue }
    }

    var body: some View {
        let colors = palette ?? (colorScheme == .dark ? .night : .day)
        let bounds = HouseMarkGeometry.bounds
        let scale = size / 120
        // Too small for eight seats: the outer row and screen still read.
        let small = size < 28
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -bounds.minX, y: -bounds.minY)
            for seat in HouseMarkGeometry.seats where seat.isOuter || !small {
                let path = Path(seat.path)
                let light = HouseMarkGeometry.brightness(of: seat, lit: lit)
                if light < 1 { context.fill(path, with: .color(colors.unlit)) }
                if light > 0 { context.fill(path, with: .color((seat.isOuter ? colors.outer : colors.inner).opacity(light))) }
            }
            context.fill(Path(HouseMarkGeometry.screenPath), with: .color(colors.outer))
        }
        .frame(width: bounds.width * scale, height: bounds.height * scale)
        .accessibilityElement()
        .accessibilityLabel("Marquee")
    }
}

#Preview {
    VStack(spacing: 24) {
        ForEach([0, 0.35, 0.7, 1], id: \.self) { HouseMark(size: 96, lit: $0) }
        HouseMark(size: 22)
    }
}
