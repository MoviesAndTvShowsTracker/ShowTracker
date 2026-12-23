import SwiftUI

/// They logged something for the two of you. Say if you weren't there.
struct TogetherNewsCard: View {
    @Environment(\.marqueeTheme) private var theme
    let news: [PairNews]
    let name: String
    /// Your diary changed.
    let onRemoved: () async -> Void
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                SeatPair(you: true, them: true, width: 22)
                Text(PairWords.news(news, name)).houseText(.row).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
            .disabled(busy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(theme.soft, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pair-news")
    }

    @ViewBuilder
    private var buttons: some View {
        Button("That's right") { answer(there: true) }.buttonStyle(HousePillStyle(wide: true))
        Button("I wasn't there") { answer(there: false) }.buttonStyle(HousePillStyle(kind: .soft, wide: true))
    }

    private func answer(there: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await PairStore.shared.answer(news, there: there)
                Haptics.seat()
                if !there {
                    if PairStore.shared.pair.kept ?? 0 > 0 { Feedback.done("You rated or wrote on it, so it stays in your diary.") }
                    await onRemoved()
                }
            } catch {
                Haptics.error()
                Feedback.failed("Couldn't save that. Try again.")
            }
        }
    }
}
