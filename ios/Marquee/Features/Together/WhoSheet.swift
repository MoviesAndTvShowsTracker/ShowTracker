import SwiftUI

/// You're both on this episode, so: together, or just you?
struct WhoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let episode: String
    let name: String
    let answer: (_ both: Bool) -> Void

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        TogetherSheet {
            SheetWords(title: "Was \(name) there?", detail: "\(title), \(episode)", centred: false)
            layout {
                Choice(them: true, title: "We both watched", detail: "Goes in both diaries") { choose(true) }
                Choice(them: false, title: "Just me", detail: "\(name) stays where they are") { choose(false) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 20)
            .padding(.bottom, 6)
        } buttons: {}
    }

    private func choose(_ both: Bool) {
        dismiss()
        answer(both)
    }
}

private struct Choice: View {
    @Environment(\.marqueeTheme) private var theme
    let them: Bool
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                SeatPair(you: true, them: them, width: 42).padding(.bottom, 12)
                Text(title).houseText(.row).foregroundStyle(theme.ink)
                Text(detail).houseText(.caption).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(theme.soft, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

extension View {
    /// Asks who watched when you tap a show you're both on.
    func asksWho(_ model: UpNextModel, when inFront: Bool = true) -> some View {
        sheet(item: Binding { inFront ? model.ask : nil } set: { model.ask = $0 }) { item in
            let next = item.track.showProgress.next
            WhoSheet(title: item.track.tvTitle ?? "Show", episode: next.map { "S\($0.season) E\($0.episode)" } ?? "", name: PairStore.shared.name) { both in
                Task { await model.answer(item, both: both) }
            }
        }
    }
}
