import SwiftUI

/// On Home while an import runs without you, and once when it's done.
struct ImportCard: View {
    @Environment(\.marqueeTheme) private var theme
    var model = ImportModel.shared
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 14) {
                SeatView(fill: failed ? 0 : model.lit).frame(width: 26).animation(MarqueeMotion.settle, value: model.lit)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).houseText(.row).foregroundStyle(theme.ink)
                    Text(detail).houseText(.caption).monospacedDigit().foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            .padding(16)
            .background(theme.soft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressablePosterStyle())
        .padding(.horizontal, 20)
        .fullScreenCover(isPresented: $open) { ImportView(model: model) }
    }

    private var failed: Bool { if case .failed = model.state { true } else { false } }

    private var title: String {
        switch model.state {
        case .done: "Full house"
        case .failed: "Your import stopped"
        default: model.source.map { "Bringing in \($0.name)" } ?? "Bringing in your history"
        }
    }

    private var detail: String {
        switch model.state {
        case .done(let summary): "\(summary.titles.formatted()) titles are in your diary"
        case .failed: "Tap to carry on"
        case .working(_, _, let titles) where titles > 0: "\(titles.formatted()) titles so far"
        default: "Getting started"
        }
    }
}
