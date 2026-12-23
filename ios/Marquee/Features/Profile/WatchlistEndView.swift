import SwiftUI

/// The night your watchlist runs out. Slide the pace and the films close up.
struct WatchlistEndView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("watchlist.pace") private var pace = 2
    let films: [LibraryEntry]

    private static let shown = 24
    private static let poster = CGSize(width: 56, height: 84)

    var body: some View {
        let end = WatchlistEnd(films: films.count, perWeek: pace)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                Text(end.title).houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Text(end.line).houseText(.body).foregroundStyle(theme.muted).padding(.top, 4)
            }
            .contentTransition(.numericText())
            .fixedSize(horizontal: false, vertical: true)
            line.padding(.top, 22)
            HouseDial(value: $pace, range: WatchlistEnd.paces, step: 1, label: "Films a week") { "\($0)" }.padding(.top, 14)
        }
        .animation(reduceMotion ? nil : MarqueeMotion.settle, value: pace)
        .padding(.horizontal, 20)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.ground)
    }

    /// From now to the night it would end at one a week. Each film sits on the night you'd get to it.
    private var line: some View {
        GeometryReader { space in
            let travel = space.size.width - Self.poster.width, row = sample
            ZStack(alignment: .topLeading) {
                ForEach(Array(row.enumerated()), id: \.element.key) { index, film in
                    CachedAsyncImage(url: AppConfig.posterURL(path: film.posterPath))
                        .frame(width: Self.poster.width, height: Self.poster.height)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .padding(.leading, 2)
                        .background(theme.ground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .offset(x: travel * Double(index) / Double(max(1, row.count - 1)) / Double(pace), y: index.isMultiple(of: 2) ? 6 : 0)
                        .zIndex(Double(row.count - index))
                        .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.76).delay(Double(index) * 0.007), value: pace)
                }
                theme.line.frame(height: 2).offset(y: 98)
                ForEach(ticks, id: \.at) { tick in
                    Text(tick.name).houseText(.small).foregroundStyle(theme.muted).fixedSize().offset(x: tick.at * travel, y: 106)
                }
            }
        }
        .frame(height: 128)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// Up to 24 posters, spread evenly through the list.
    private var sample: [LibraryEntry] {
        guard films.count > Self.shown else { return films }
        return (0..<Self.shown).map { films[$0 * films.count / Self.shown] }
    }

    /// "Now", then up to four months or years along the line.
    private var ticks: [(at: Double, name: String)] {
        let calendar = Calendar.house, now = Date.now, end = WatchlistEnd(films: films.count, perWeek: 1, now: now).end
        let whole = end.timeIntervalSince(now), months = whole / (30.4 * 86400)
        let step = [1, 2, 3, 6, 12, 24, 60, 120, 240].first { months / Double($0) < 4.5 } ?? 480
        guard var date = calendar.dateInterval(of: step >= 12 ? .year : .month, for: now)?.start else { return [(0, "Now")] }
        var ticks = [(at: 0.0, name: "Now")]
        while let next = calendar.date(byAdding: .month, value: step, to: date), next < end {
            let at = next.timeIntervalSince(now) / whole
            if at > 0.14, at < 0.97 { ticks.append((at, next.formatted(step >= 12 ? .dateTime.year() : .dateTime.month(.abbreviated)))) }
            date = next
        }
        return ticks
    }
}
