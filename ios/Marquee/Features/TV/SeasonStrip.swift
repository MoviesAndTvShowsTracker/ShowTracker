import SwiftUI

/// Slide along the seasons. Taller means more episodes, fuller means more of them watched.
struct SeasonStrip: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    let model: SeasonStripModel
    @Binding var selected: Int
    /// The season to run a wave from, when one was just finished.
    var finished: Int?
    @State private var width: CGFloat = 1
    @State private var waves = 0

    init(model: SeasonStripModel, selected: Binding<Int>, finished: Int? = nil) {
        self.model = model
        _selected = selected
        self.finished = finished
    }

    var body: some View {
        let slot = width / CGFloat(max(model.bars.count, 1))
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(model.bars, id: \.season) { bar in
                let on = bar.season == selected
                VStack(spacing: 6) {
                    Capsule()
                        .fill(theme.seatOff)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(theme.seat).frame(height: bar.height * bar.fill)
                        }
                        .clipShape(Capsule())
                        .frame(width: min(on ? 24 : 20, slot * (on ? 0.92 : 0.68)), height: bar.height)
                        .modifier(Wave(trigger: reduceMotion ? 0 : waves, distance: abs(bar.season - (finished ?? bar.season))))
                    Capsule()
                        .fill(on ? theme.fill : .clear)
                        .frame(width: min(slot, 24), height: 3)
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
            }
        }
        .frame(height: SeasonStripModel.tallest + 9, alignment: .bottom)
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.press, value: selected)
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: model)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { touch in
                move(to: model.season(at: touch.location.x, width: width, rightToLeft: direction == .rightToLeft))
            }
        )
        .onChange(of: finished) { if finished != nil { waves += 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Season")
        .accessibilityValue(spoken)
        .accessibilityIdentifier("seasonStrip")
        .accessibilityAdjustableAction { step in
            guard let index = model.bars.firstIndex(where: { $0.season == selected }) else { return }
            let next = step == .increment ? index + 1 : index - 1
            if model.bars.indices.contains(next) { move(to: model.bars[next].season) }
        }
    }

    private var spoken: String {
        guard let bar = model.bars.first(where: { $0.season == selected }) else { return "Specials" }
        return "Season \(bar.season) of \(model.bars.count), \(Int((bar.fill * 100).rounded())) percent watched"
    }

    private func move(to season: Int) {
        guard season != selected else { return }
        selected = season
        Haptics.tick()
    }
}

/// Each bar hops in turn, spreading out from the season you finished.
private struct Wave: ViewModifier {
    let trigger: Int
    let distance: Int

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { bar, scale in
            bar.scaleEffect(y: scale, anchor: .bottom)
        } keyframes: { _ in
            LinearKeyframe(1, duration: 0.01 + Double(min(distance, 20)) * 0.035)
            CubicKeyframe(1.28, duration: 0.12)
            SpringKeyframe(1, duration: 0.5, spring: Spring(response: 0.23, dampingRatio: 0.5))
        }
    }
}
