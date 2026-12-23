import SwiftUI

/// Your genres flowing through the years. Pick one to follow it.
struct TasteStream: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let taste: TasteYears
    @State private var genre: String?
    @State private var poured = false

    private static let height: CGFloat = 170

    var body: some View {
        let chosen = genre.flatMap { taste.genres.contains($0) ? $0 : nil } ?? taste.first
        VStack(alignment: .leading, spacing: 16) {
            Text(taste.title(chosen))
                .houseText(.heading)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("taste-title")
                .padding(.horizontal, 20)
            stream(chosen)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(taste.genres, id: \.self) { name in
                        Button(name) { pick(name) }
                            .buttonStyle(ChipStyle(on: name == chosen))
                            .accessibilityAddTraits(name == chosen ? .isSelected : [])
                    }
                }
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.soft)
        // Chips on a soft page need a step of their own.
        .environment(\.marqueeTheme, chips)
    }

    private var chips: MarqueeTheme {
        MarqueeTheme(ground: theme.soft, soft: theme.soft.mix(with: theme.ink, by: 0.09), line: theme.line, ink: theme.ink, muted: theme.muted,
                     fill: theme.fill, onFill: theme.onFill, seat: theme.seat, seatOff: theme.seatOff, tint: theme.tint)
    }

    private func stream(_ chosen: String) -> some View {
        let bands = taste.bands(height: Self.height)
        return VStack(spacing: 8) {
            ZStack {
                ForEach(Array(taste.genres.enumerated()), id: \.element) { index, name in
                    let band = Band(slices: bands[index]), on = name == chosen
                    band.fill(on ? theme.seat : theme.soft.mix(with: theme.fill, by: index.isMultiple(of: 2) ? 0.32 : 0.22))
                        .overlay { band.stroke(theme.soft, lineWidth: 2) }
                        .contentShape(band)
                        .onTapGesture { pick(name) }
                }
            }
            .frame(height: Self.height)
            // It pours in from the left once.
            .mask(alignment: .leading) {
                GeometryReader { Rectangle().frame(width: poured || reduceMotion ? $0.size.width : 0) }
            }
            .animation(reduceMotion ? nil : MarqueeMotion.settle, value: chosen)
            HStack {
                let years = taste.years.compactMap(\.year), marks = years.count > 5 ? [0, years.count / 3, years.count * 2 / 3, years.count - 1] : Array(years.indices)
                ForEach(marks, id: \.self) { place in
                    Text(String(years[place])).houseText(.small).foregroundStyle(theme.muted)
                    if place != marks.last { Spacer(minLength: 0) }
                }
            }
            .padding(.horizontal, 20)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onScrollVisibilityChange(threshold: 0.5) { seen in
            if seen, !poured { withAnimation(.easeInOut(duration: 0.8)) { poured = true } }
        }
        .accessibilityElement()
        .accessibilityLabel("Genres over the years")
        .accessibilityValue(taste.title(chosen))
    }

    private func pick(_ name: String) {
        guard name != genre ?? taste.first else { return }
        Haptics.tick()
        genre = name
    }

    private struct Band: Shape {
        let slices: [TasteYears.Slice]

        func path(in box: CGRect) -> Path {
            Path { path in
                guard slices.count > 1 else { return }
                func x(_ place: Int) -> CGFloat { box.width * CGFloat(place) / CGFloat(slices.count - 1) }
                func curve(to end: CGPoint, from start: CGPoint) {
                    let middle = (start.x + end.x) / 2
                    path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
                }
                let tops = slices.indices.map { CGPoint(x: x($0), y: slices[$0].top) }
                let bottoms = slices.indices.reversed().map { CGPoint(x: x($0), y: slices[$0].bottom) }
                path.move(to: tops[0])
                for (start, end) in zip(tops, tops.dropFirst()) { curve(to: end, from: start) }
                path.addLine(to: bottoms[0])
                for (start, end) in zip(bottoms, bottoms.dropFirst()) { curve(to: end, from: start) }
                path.closeSubpath()
            }
        }
    }
}
