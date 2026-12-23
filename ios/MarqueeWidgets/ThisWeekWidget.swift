import SwiftUI
import WidgetKit

struct ThisWeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekStatsWidget", provider: SnapshotProvider()) { entry in
            ThisWeekFace(entry: entry)
        }
        .configurationDisplayName("This week")
        .description("What's on in the next seven days, or how much you've watched.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct ThisWeekFace: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        if family == .systemSmall {
            WatchedFace(watched: entry.snapshot?.watched(on: entry.date) ?? .init(minutes: 0, films: 0, episodes: 0))
                .houseWidget(url: WidgetSnapshot.statsURL)
        } else {
            WeekAheadFace(snapshot: entry.snapshot, date: entry.date).houseWidget(url: WidgetSnapshot.homeURL)
        }
    }
}

private struct WatchedFace: View {
    @Environment(\.marqueeTheme) private var theme
    let watched: WidgetSnapshot.Watched

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").houseText(.small).foregroundStyle(theme.muted)
            Spacer(minLength: 0)
            Text(watched.time)
                .houseText(.title)
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .widgetAccentable()
            Text(watched.detail).houseText(.small).foregroundStyle(theme.muted).lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct WeekAheadFace: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.marqueeTheme) private var theme
    let snapshot: WidgetSnapshot?
    let date: Date

    var body: some View {
        // With no diary there's still a week.
        let shown = snapshot ?? WidgetSnapshot(upNext: nil, week: [], watched: nil, streak: 0, updatedAt: date)
        let line = shown.next(from: date) ?? "Nothing new. A good week to catch up."
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").houseText(.section).foregroundStyle(theme.ink)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                ForEach(shown.days(from: date)) { day in
                    VStack(spacing: 5) {
                        Text(day.letter).houseText(.small).foregroundStyle(theme.muted)
                        WidgetSeat(lit: day.lands, written: true)
                            .frame(height: 30)
                            .overlay {
                                Text("\(day.number)")
                                    .font(.custom(HouseText.row.fontName(bold: true), fixedSize: 13))
                                    .monospacedDigit()
                                    .foregroundStyle(day.lands && mode == .fullColor ? theme.ground : theme.ink)
                            }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, -8)
            Spacer(minLength: 4)
            Text(line).houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week. \(line)")
    }
}
