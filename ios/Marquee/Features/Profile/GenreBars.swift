import SwiftUI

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
