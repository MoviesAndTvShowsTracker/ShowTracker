import SwiftUI

/// Two lines through the year. Slide along to see where you were.
struct YearRaceView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    let race: YearRace
    @State private var day: Int?
    @State private var drawn = false

    var body: some View {
        let words = race.words(day ?? race.today)
        VStack(alignment: .leading, spacing: 4) {
            Text(words.title).houseText(.heading).accessibilityAddTraits(.isHeader).accessibilityIdentifier("race-title")
            Text(words.line).houseText(.body).foregroundStyle(theme.muted).lineLimit(textSize.isAccessibilitySize ? nil : 3)
            chart.frame(height: 190).padding(.top, 14)
        }
        .foregroundStyle(theme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 32)
    }

    private var chart: some View {
        GeometryReader { space in
            let size = CGSize(width: space.size.width, height: space.size.height - 26), at = min(day ?? race.today, race.today)
            ZStack(alignment: .topLeading) {
                Line(values: race.last, most: race.most * 1.06)
                    .stroke(theme.muted.opacity(0.5), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    .frame(width: size.width, height: size.height)
                Line(values: race.mine, most: race.most * 1.06)
                    .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
                    .stroke(theme.seat, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .frame(width: size.width, height: size.height)
                Group {
                    Rectangle().fill(theme.ink).frame(width: 1.5, height: size.height).position(x: x(at, size), y: size.height / 2)
                    Circle().fill(theme.muted).frame(width: 10, height: 10).position(x: x(at, size), y: y(race.last[min(at, race.last.count - 1)], size))
                    Circle().fill(theme.seat).frame(width: 15, height: 15).padding(3).background(theme.ground, in: Circle()).position(x: x(at, size), y: y(race.mine[at], size))
                }
                .opacity(drawn || reduceMotion ? 1 : 0)
                ForEach([0, 3, 6, 9], id: \.self) { month in
                    Text(Calendar.house.shortStandaloneMonthSymbols[month]).houseText(.small).foregroundStyle(theme.muted).fixedSize()
                        .offset(x: size.width * CGFloat(month) / 12, y: size.height + 8)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .contentShape(Rectangle())
            .gesture(SidewaysPan { move(to: $0.x, size, ended: $0.ended) })
            .onScrollVisibilityChange(threshold: 0.5) { seen in
                if seen, !drawn { withAnimation(.easeOut(duration: 0.9)) { drawn = true } }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityIdentifier("race")
        .accessibilityLabel("Hours so far, this year and last")
        .accessibilityValue(race.words(day ?? race.today).line)
        .accessibilityAdjustableAction { move in
            let new = max(0, min(day ?? race.today, race.today) + (move == .increment ? 7 : -7))
            day = new >= race.today ? nil : new
        }
    }

    private func x(_ day: Int, _ size: CGSize) -> CGFloat { size.width * CGFloat(day) / CGFloat(max(race.last.count - 1, 1)) }
    private func y(_ hours: Double, _ size: CGSize) -> CGFloat { size.height * (1 - hours / (race.most * 1.06)) }

    private func move(to x: CGFloat, _ size: CGSize, ended: Bool) {
        let new = ended ? nil : min(race.today, max(0, Int((x / size.width * CGFloat(race.last.count - 1)).rounded())))
        // A tick each week, not each day.
        if let new, new / 7 != (day ?? race.today) / 7 { Haptics.tick() }
        withAnimation(ended && !reduceMotion ? MarqueeMotion.settle : nil) { day = new }
    }

    private struct Line: Shape {
        let values: [Double]
        let most: Double
        func path(in box: CGRect) -> Path {
            Path { path in
                for (day, hours) in values.enumerated() {
                    let point = CGPoint(x: box.width * CGFloat(day) / 364, y: box.height * (1 - hours / max(most, 1)))
                    if day == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
}
