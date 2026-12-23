import SwiftUI

/// How far a page's header is folded away. Only the header reads it, so rows don't redraw as you scroll.
@MainActor
@Observable
final class HeaderFold {
    private(set) var amount: CGFloat = 0
    @ObservationIgnored var limit: CGFloat = 0
    /// While we place the list ourselves, the header stays as it is.
    @ObservationIgnored var placing = false
    /// Where in the list folding starts. A list can open part-way down with the header still whole.
    @ObservationIgnored private var start: CGFloat = 0

    var progress: CGFloat { limit > 0 ? amount / limit : 0 }

    func scrolled(to y: CGFloat) {
        let y = max(0, y)
        if placing {
            start = max(0, y - amount)
        } else {
            start = min(start, y)
        }
        let next = min(max(0, y - start), limit)
        if abs(next - amount) > 0.25 { amount = next }
    }
}

/// Slides the header up by the fold.
struct Folded: ViewModifier {
    let fold: HeaderFold

    func body(content: Content) -> some View {
        content.offset(y: -fold.amount)
    }
}

/// A haze of the page's ground, so the clock reads over any picture. It turns solid once the picture has gone.
struct FoldedBarGround: View {
    @Environment(\.marqueeTheme) private var theme
    let fold: HeaderFold

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.ground.opacity(0.8), theme.ground.opacity(0.45), theme.ground.opacity(0)], startPoint: .top, endPoint: .bottom)
            theme.ground.opacity(max(0, (fold.progress - 0.55) / 0.35))
        }
    }
}

/// The page's name in the bar, once the big one has folded away.
struct FoldedTitle: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let fold: HeaderFold

    var body: some View {
        Text(title)
            .houseText(.row)
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .opacity(fold.progress > 0.85 ? 1 : 0)
            .animation(MarqueeMotion.reduced, value: fold.progress > 0.85)
            .accessibilityHidden(fold.progress <= 0.85)
    }
}
