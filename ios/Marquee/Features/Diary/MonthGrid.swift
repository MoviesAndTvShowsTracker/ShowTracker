import SwiftUI

/// The month as a grid: a poster on every day you watched something.
struct MonthGrid: View {
    @Environment(\.marqueeTheme) private var theme
    let month: MonthModel
    /// Nil in the months you're not looking at.
    let selected: Int?
    let today: Int?
    let pick: (Int) -> Void

    static let gap: CGFloat = 5
    static let margin: CGFloat = 16

    static func height(width: CGFloat, month: MonthModel) -> CGFloat {
        let rows = CGFloat((month.leadingBlanks + month.days.count + 6) / 7)
        return cell(width).height * rows + gap * (rows - 1)
    }

    private static func cell(_ width: CGFloat) -> CGSize {
        let side = max(0, (width - margin * 2 - gap * 6) / 7)
        return CGSize(width: side, height: side / 0.78)
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: 7), spacing: Self.gap) {
            // Below zero, so a blank never shares an id with a day.
            ForEach(-month.leadingBlanks..<0, id: \.self) { _ in Color.clear.accessibilityHidden(true) }
            ForEach(month.days, id: \.number) { day in cell(day) }
        }
        .padding(.horizontal, Self.margin)
    }

    private func cell(_ day: MonthModel.Day) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let on = day.number == selected
        return Button { pick(day.number) } label: {
            Color.clear
                .aspectRatio(0.78, contentMode: .fit)
                .background { if !day.isFuture { theme.soft } }
                .overlay {
                    if let path = day.posterPath {
                        CachedAsyncImage(url: AppConfig.posterURL(path: path, size: "w154"))
                    }
                }
                .overlay(alignment: day.posterPath == nil ? .bottom : .bottomLeading) { number(day) }
                .overlay(alignment: .topTrailing) {
                    if day.count > 1 {
                        Circle().fill(theme.seat).stroke(.white, lineWidth: 1.5).frame(width: 9, height: 9).padding(4)
                    }
                }
                .clipShape(shape)
                .overlay { if on { shape.inset(by: -1.5).stroke(theme.seat, lineWidth: 3) } }
                .contentShape(shape)
        }
        .buttonStyle(PressablePosterStyle())
        .disabled(day.isFuture)
        .accessibilityLabel(month.start.formatted(.dateTime.month(.wide)) + " \(day.number)")
        .accessibilityValue(day.count == 0 ? "" : day.count == 1 ? "1 logged" : "\(day.count) logged")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func number(_ day: MonthModel.Day) -> some View {
        let isToday = day.number == today
        return Text("\(day.number)")
            .houseText(.small)
            .monospacedDigit()
            .foregroundStyle(isToday ? theme.onFill : day.isFuture ? theme.muted : theme.ink)
            .frame(minWidth: 24)
            .background {
                if isToday { Capsule().fill(theme.fill) } else if day.posterPath != nil { Capsule().fill(theme.ground) }
            }
            .padding(3)
            // The cell can't grow, so neither can its number.
            .dynamicTypeSize(...DynamicTypeSize.large)
    }
}
