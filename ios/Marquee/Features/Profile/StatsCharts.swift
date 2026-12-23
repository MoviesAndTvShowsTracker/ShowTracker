import SwiftUI

/// Bars you can tap. One is chosen and says its value; the rest stay quiet.
struct SeatBars: View {
    struct Item {
        let label: String
        let spoken: String
        let value: String
        let amount: Int
    }

    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    let items: [Item]
    var height: CGFloat = 116
    @State private var chosen: Int?
    @State private var risen = false

    init(items: [Item], start: Int?, height: CGFloat = 116) {
        self.items = items
        self.height = height
        _chosen = State(initialValue: start)
    }

    var body: some View {
        let most = max(items.map(\.amount).max() ?? 0, 1)
        // Every label when they fit, every other one when they don't.
        let step = items.count > 12 || (textSize.isAccessibilitySize && items.count > 5) ? 2 : 1
        HStack(alignment: .bottom, spacing: items.count > 12 ? 3 : 6) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index], on = index == chosen
                Button {
                    guard !on else { return }
                    Haptics.tick()
                    withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { chosen = index }
                } label: {
                    VStack(spacing: 5) {
                        Text(on ? item.value : " ").houseText(.caption).fontWeight(.bold).foregroundStyle(theme.ink).fixedSize().frame(width: 0)
                        UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 5, bottomTrailingRadius: 5, topTrailingRadius: 9, style: .continuous)
                            .fill(on ? theme.seat : theme.seatOff)
                            .frame(height: max(4, height * CGFloat(item.amount) / CGFloat(most)))
                            .scaleEffect(y: risen || reduceMotion ? 1 : 0, anchor: .bottom)
                            .animation(MarqueeMotion.settle.delay(Double(index) * 0.018), value: risen)
                        Text(index % step == 0 ? item.label : " ")
                            .houseText(.small)
                            .foregroundStyle(on ? theme.ink : theme.muted)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(width: 0)
                    }
                    .frame(maxWidth: 64, alignment: .bottom)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.spoken)
                .accessibilityValue(item.value)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // End values are wider than their bars.
        .padding(.horizontal, items.count > 9 ? 12 : 0)
        .onAppear { risen = true }
        .accessibilityElement(children: .contain)
    }
}

/// Each genre's share of your hours.
struct GenreBars: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    let genres: [StatsPage.Genre]

    var body: some View {
        VStack(spacing: 14) {
            ForEach(genres, id: \.name) { genre in
                let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    Text(genre.name == "Science Fiction" ? "Sci-Fi" : genre.name)
                        .houseText(.row)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: textSize.isAccessibilitySize ? nil : 104, alignment: .leading)
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.seatOff)
                            Capsule().fill(theme.seat).frame(width: max(12, space.size.width * CGFloat(genre.percent) / CGFloat(max(genres.first?.percent ?? 1, 1))))
                        }
                    }
                    .frame(height: 12)
                    Text("\(genre.percent)%").houseText(.caption).fontWeight(.bold).monospacedDigit().frame(minWidth: 42, alignment: .trailing)
                }
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(genre.name), \(genre.percent) percent of your hours")
            }
        }
    }
}
