import SwiftUI
import WidgetKit

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: SnapshotProvider()) { entry in
            StreakFace(days: entry.snapshot?.streak(on: entry.date) ?? 0).houseWidget(url: WidgetSnapshot.statsURL, tinted: true)
        }
        .configurationDisplayName("Streak")
        .description("Days in a row you've watched something.")
        .supportedFamilies([.systemSmall])
    }
}

private struct StreakFace: View {
    @Environment(\.marqueeTheme) private var theme
    let days: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A seat for each of the last seven days.
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { WidgetSeat(lit: $0 < days, onTint: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            Text("\(days)")
                .houseText(.display)
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .widgetAccentable()
                // Large figures carry space on their left; this lines them up with the words.
                .padding(.leading, -3)
            Text(days == 0 ? "Watch something tonight" : days == 1 ? "day so far" : "days in a row")
                .houseText(.small)
                .foregroundStyle(theme.muted)
                .lineLimit(2)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days == 0 ? "No streak. Watch something tonight." : "Streak: \(days) \(days == 1 ? "day" : "days in a row")")
    }
}
