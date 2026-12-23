import SwiftUI

/// Shows you left, as rows of seats: lit up to the episode you walked out on.
struct WalkOutsView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let out: WalkOuts
    @State private var lit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(out.title).houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            Text("Shows you walked out of, and where.").houseText(.body).foregroundStyle(theme.muted)
            VStack(spacing: 6) { ForEach(Array(out.shows.enumerated()), id: \.element.key) { row($1, $0) } }.padding(.top, 14)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 32)
        .onScrollVisibilityChange(threshold: 0.3) { if $0 { lit = true } }
    }

    private func row(_ show: LibraryEntry, _ place: Int) -> some View {
        let seen = show.watched ?? 0, all = show.aired ?? 0, seats = WalkOuts.seats(seen: seen, of: all)
        let words = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return MediaNavLink(id: Int(show.id) ?? 0, kind: .tv) {
            HStack(spacing: 13) {
                CachedAsyncImage(url: AppConfig.posterURL(path: show.posterPath))
                    .frame(width: 38, height: 57)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    words {
                        Text(show.title).houseText(.row).foregroundStyle(theme.ink).lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(seen) of \(all)").houseText(.caption).foregroundStyle(theme.muted).monospacedDigit().fixedSize()
                    }
                    HStack(spacing: 2.5) {
                        ForEach(0..<seats.all, id: \.self) { index in
                            UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 5, style: .continuous)
                                .fill(index < seats.lit && (lit || reduceMotion) ? theme.seat : theme.seatOff)
                                .frame(maxWidth: 20)
                                .animation(reduceMotion ? nil : MarqueeMotion.seat.delay(Double(place) * 0.06 + Double(index) * 0.025), value: lit)
                        }
                    }
                    .frame(height: 15)
                }
            }
            .frame(minHeight: 63)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(show.title). You left after \(seen) of \(all) episodes.")
        }
    }
}
