import SwiftUI

/// A season for two: each episode is a pair of seats, yours above theirs. Slide along it to ask about one.
struct PairStrip: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    /// Episode numbers, in order.
    let episodes: [Int]
    let mine: Set<Int>
    let theirs: Set<Int>
    @Binding var touched: Int?
    /// Goes up when you've both finished it.
    var waves = 0
    let name: String
    let spoken: String
    /// Where a VoiceOver swipe starts from.
    let start: Int
    @State private var width: CGFloat = 1

    /// The most that fit and can still be touched one at a time.
    static let most = 26

    /// Long seasons show the part around where you are.
    static func window(_ all: [Int], around next: Int?) -> [Int] {
        guard all.count > most else { return all }
        let here = next.flatMap { all.firstIndex(of: $0) } ?? all.count - 1
        let from = min(max(0, here - most / 2), all.count - most)
        return Array(all[from..<(from + most)])
    }

    var body: some View {
        let slot = width / CGFloat(max(episodes.count, 1)), seat = min(23, slot * 0.8)
        HStack(alignment: .top, spacing: 0) {
            ForEach(episodes, id: \.self) { number in
                let on = touched == number
                VStack(spacing: 5) {
                    SeatPair(you: mine.contains(number), them: theirs.contains(number), width: seat, axis: .vertical)
                        .modifier(Wave(trigger: reduceMotion ? 0 : waves, distance: abs((episodes.last ?? 0) - number)))
                    Text("\(number)")
                        .houseText(.small)
                        .monospacedDigit()
                        .dynamicTypeSize(.large)
                        .fixedSize()
                        .foregroundStyle(on ? theme.ink : theme.muted)
                        .opacity(on || shows(number) ? 1 : 0)
                        .frame(width: 1)
                    Capsule().fill(on ? theme.fill : .clear).frame(width: min(slot, 24), height: 3)
                }
                .offset(y: on && !reduceMotion ? -4 : 0)
                .frame(maxWidth: .infinity)
            }
        }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.press, value: touched)
        .padding(.top, 8)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .gesture(SidewaysPan { touch in move(to: touch.x) })
        .simultaneousGesture(SpatialTapGesture().onEnded { move(to: $0.location.x) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Episodes, you and \(name)")
        .accessibilityValue(spoken)
        .accessibilityIdentifier("pair-strip")
        .accessibilityAdjustableAction { step in
            let index = episodes.firstIndex(of: touched ?? start) ?? 0
            let next = touched == nil ? index : step == .increment ? index + 1 : index - 1
            if episodes.indices.contains(next) { touched = episodes[next] }
        }
    }

    /// Every number while there's room, then every fifth.
    private func shows(_ number: Int) -> Bool {
        guard episodes.count > 13 else { return true }
        // The one you're touching needs the room beside it.
        if let touched, abs(touched - number) < 3 { return false }
        return number == episodes.first || (number % 5 == 0 && number - (episodes.first ?? 0) > 1)
    }

    private func move(to x: CGFloat) {
        let share = max(0, min(0.999, x / width)), along = direction == .rightToLeft ? 0.999 - share : share
        let number = episodes[Int(along * CGFloat(episodes.count))]
        guard number != touched else { return }
        touched = number
        Haptics.tick()
    }
}
