import SwiftUI

/// Today, Yesterday, or a day you pick. The third opens the calendar, then shows the day.
struct WatchDayPills: View {
    @Environment(\.marqueeTheme) private var theme
    @Binding var day: WatchDay
    @Binding var calendarOpen: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { pills }
            VStack(alignment: .leading, spacing: 8) { pills }
        }
    }

    @ViewBuilder
    private var pills: some View {
        pill("Today", on: day == .today) {
            day = .today
            calendarOpen = false
        }
        pill("Yesterday", on: day == .yesterday) {
            day = .yesterday
            calendarOpen = false
        }
        pill(day.isCustom ? day.label() : "Pick a day", on: day.isCustom) {
            if !day.isCustom { day = .custom(Calendar.current.date(byAdding: .day, value: -2, to: .now) ?? .now) }
            calendarOpen.toggle()
        }
    }

    private func pill(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick()
            action()
        } label: {
            Text(title)
                .houseText(.row)
                .fixedSize()
                .foregroundStyle(on ? theme.onFill : theme.ink)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? theme.fill : theme.soft, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
