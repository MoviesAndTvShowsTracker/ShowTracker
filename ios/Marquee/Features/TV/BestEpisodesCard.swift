import SwiftUI

/// "Your best episodes": the ones you rated highest.
struct BestEpisodesCard: View {
    @Environment(\.marqueeTheme) private var theme
    let entries: [EpisodeRatingsSummary.Entry]
    let onSelect: (EpisodeRatingsSummary.Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionKicker(text: "Your best episodes")
            ForEach(entries, id: \.key) { entry in
                Button { onSelect(entry) } label: {
                    HStack(spacing: 12) {
                        Text("S\(entry.season) E\(entry.episode)")
                            .houseText(.caption)
                            .monospacedDigit()
                            .foregroundStyle(theme.muted)
                            .frame(minWidth: 58, alignment: .leading)
                        Text(entry.name ?? "Episode \(entry.episode)")
                            .houseText(.row)
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SeatRow(rating: entry.stars)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
