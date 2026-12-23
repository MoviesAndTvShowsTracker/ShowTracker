import SwiftUI

/// This year in hours, split between TV and films. The same dark card day and night.
struct YearCard: View {
    let model: ProfileModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.thisYear ? "This year" : "All time").houseText(.row).foregroundStyle(MarqueeTheme.night.fill)
            Text("\(model.hours.formatted()) \(model.hours == 1 ? "hour" : "hours")")
                .houseText(.display)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            GeometryReader { space in
                HStack(spacing: 4) {
                    if model.tvShare > 0 {
                        Capsule().fill(MarqueeTheme.night.fill).frame(width: max(14, (space.size.width - 4) * model.tvShare))
                    }
                    if model.tvShare < 1 { Capsule().fill(MarqueeTheme.night.seat) }
                }
            }
            .frame(height: 14)
            .padding(.top, 10)
            .padding(.bottom, 8)
            HStack {
                if model.tvHours > 0 { Text("TV \(model.tvHours.formatted()) h") }
                Spacer()
                if model.filmHours > 0 { Text("Films \(model.filmHours.formatted()) h") }
            }
            .houseText(.caption)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(MarqueeTheme.day.fill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.thisYear ? "This year" : "All time"), \(model.hours) hours. TV \(model.tvHours), films \(model.filmHours).")
        .accessibilityHint("Opens your stats")
    }
}
