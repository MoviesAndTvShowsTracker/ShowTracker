import SwiftUI

/// Seven days with a dot for each show. Pick a day to see it.
struct WeekStrip: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppPreferences.self) private var preferences
    @AppStorage("home.nudgeOffered") private var nudgeOffered = false
    @State private var chosen: String?
    let week: WeekModel

    var body: some View {
        let day = week.days.first { $0.key == chosen } ?? week.days.first
        VStack(alignment: .leading, spacing: 0) {
            HomeHeading(title: "This week")
            HStack(spacing: 2) {
                ForEach(week.days) { item in dayButton(item, on: item.key == day?.key) }
            }
            .padding(.horizontal, 12)
            if let day { list(day).padding(.horizontal, 20) }
            if !nudgeOffered, !preferences.episodeAlertsEnabled, week.days.contains(where: { !$0.shows.isEmpty }) {
                nudge
            }
        }
    }

    private func dayButton(_ day: WeekModel.Day, on: Bool) -> some View {
        Button {
            guard !on else { return }
            Haptics.tick()
            withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { chosen = day.key }
        } label: {
            VStack(spacing: 2) {
                Text(day.short).houseText(.small).foregroundStyle(on ? theme.ink : theme.muted)
                Text("\(day.number)").houseText(.section).foregroundStyle(theme.ink).monospacedDigit()
                HStack(spacing: 3) {
                    ForEach(0..<min(3, day.shows.count), id: \.self) { _ in Circle().fill(theme.seat).frame(width: 6, height: 6) }
                }
                .frame(height: 6)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(on ? theme.tint : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day.title) \(day.number)")
        .accessibilityValue(day.shows.isEmpty ? "Nothing new" : day.shows.count == 1 ? "1 show" : "\(day.shows.count) shows")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func list(_ day: WeekModel.Day) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.title)
                .houseText(.row)
                .foregroundStyle(theme.fill)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            if day.shows.isEmpty {
                Text("Nothing new. A good night for something you started.")
                    .houseText(.body)
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(day.shows) { show in
                NavigationLink(value: TitleRoute.show(show.tvId)) {
                    TitleLine(title: .show(show.tvId), name: show.title, posterPath: show.posterPath, detail: show.detail)
                }
                .buttonStyle(PressablePosterStyle())
            }
        }
        .id(day.key)
        .transition(.opacity)
    }

    private var nudge: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Want a nudge the morning it lands?")
                .houseText(.row)
                .foregroundStyle(theme.ink)
            HStack(spacing: 10) {
                Button("Yes") {
                    preferences.episodeAlertsEnabled = true
                    PushRegistration.requestAndRegister()
                    answer()
                }
                .buttonStyle(HousePillStyle())
                Button("Not now", action: answer).buttonStyle(HousePillStyle(kind: .soft))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .transition(.opacity)
    }

    private func answer() {
        Haptics.seat()
        withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { nudgeOffered = true }
    }
}
