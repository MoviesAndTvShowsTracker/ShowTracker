import SwiftUI

/// Your hours, and the house they filled.
struct StatsHero: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    let page: StatsPage
    let house: HouseNights?
    @Binding var range: StatsRangeKey
    let failed: Bool
    @State private var order = SeatOrder.calendar
    @State private var touched: Int?

    /// A week and a decade have only one way to sit.
    private var sortable: Bool { range == .month || range == .year }

    var body: some View {
        let order = sortable ? order : .calendar, words = words(order)
        VStack(alignment: .leading, spacing: 0) {
            HouseSegments(selection: $range, options: StatsRangeKey.allCases.map { ($0, $0.title) })
            if failed { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20).padding(.top, 10) }
            VStack(alignment: .leading, spacing: 2) {
                Text(words.big)
                    .houseText(.display)
                    .foregroundStyle(theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("stats-big")
                // Two lines kept, so nothing jumps while you read along the seats.
                Text(words.line).houseText(.body).foregroundStyle(theme.muted).lineLimit(textSize.isAccessibilitySize ? 8 : 2, reservesSpace: !textSize.isAccessibilitySize)
            }
            .animation(reduceMotion || touched != nil ? nil : MarqueeMotion.settle, value: words.big)
            .accessibilityElement(children: .combine)
            .padding(.top, 20)
            if let house {
                SeatHouse(house: house, range: range, order: order, touched: $touched, velvet: true)
                    .frame(height: 318)
                    .padding(.horizontal, -20)
                    .padding(.top, 4)
                    .modifier(SeatVoice(house: house, range: range, touched: $touched))
                if sortable {
                    let chips = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    chips { ForEach(SeatOrder.allCases) { chip($0) } }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                        .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func words(_ order: SeatOrder) -> (big: String, line: String) {
        if let house, let touched {
            return touched < house.nights.count ? house.reading(house.nights[touched]) : house.reading(house.months[touched - house.nights.count])
        }
        return (page.quiet ? "Nothing yet" : StatsPage.time(page.minutes), house?.line(range, order) ?? page.since)
    }

    private func chip(_ option: SeatOrder) -> some View {
        let on = option == order
        return Button(option.title) {
            guard !on else { return }
            Haptics.tick()
            order = option
        }
        .buttonStyle(ChipStyle(on: on))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// VoiceOver walks the lit seats, latest first.
private struct SeatVoice: ViewModifier {
    let house: HouseNights
    let range: StatsRangeKey
    @Binding var touched: Int?

    func body(content: Content) -> some View {
        let lit = range == .all ? house.months.indices.filter { house.months[$0].minutes > 0 }.map { $0 + house.nights.count }
            : house.nights.indices.filter { house.includes(house.nights[$0], in: range) && house.nights[$0].minutes > 0 }
        content
            .accessibilityElement()
            .accessibilityIdentifier("seats")
            .accessibilityLabel(range == .all ? "A seat for every month" : "A seat for every night")
            .accessibilityValue(touched.map { seat in
                let words = seat < house.nights.count ? house.reading(house.nights[seat]) : house.reading(house.months[seat - house.nights.count])
                return "\(words.big), \(words.line)"
            } ?? "\(lit.count) lit")
            .accessibilityAdjustableAction { move in
                guard let last = lit.last else { return }
                let at = touched.flatMap { lit.firstIndex(of: $0) }
                touched = at.map { lit[min(lit.count - 1, max(0, $0 + (move == .increment ? 1 : -1)))] } ?? last
            }
    }
}

/// One of a few small choices.
struct ChipStyle: ButtonStyle {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let on: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .houseText(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(on ? theme.onFill : theme.ink)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(on ? theme.fill : theme.soft, in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(MarqueeMotion.press, value: configuration.isPressed)
            .animation(reduceMotion ? nil : MarqueeMotion.settle, value: on)
    }
}
