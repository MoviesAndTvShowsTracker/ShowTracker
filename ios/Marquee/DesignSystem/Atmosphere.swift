import SwiftUI

private struct MarqueeCanvasModifier: ViewModifier {
    @Environment(\.marqueeTheme) private var theme

    func body(content: Content) -> some View {
        content
            .background {
                theme.surface.ignoresSafeArea()
            }
            .containerBackground(theme.surface, for: .navigation)
            // Let the system scroll-edge material do the work — a forced
            // toolbarBackground reads as a hard slab over posters (esp. iOS 27
            // hard default). Soft edge = Music / Apple TV style fade.
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollContentBackground(.hidden)
    }
}

/// Film / TV detail — hero underlaps the status bar.
/// Same soft top edge as Films/TV landings (`e32c539`); system bar stays hidden
/// so custom back/share chrome can sit on the blur.
///
/// Search handoff (iOS 18+): if the previous screen still has an active
/// `.searchable` session, a *static* `.toolbar(.hidden)` is ignored and the
/// soft scroll-edge dies with it — buttons sit too low and the top looks
/// unblurred. Films/TV never hit this (no searchable). Fix: start visible,
/// then hide on appear (known SwiftUI workaround).
private struct MarqueeDetailCanvasModifier: ViewModifier {
    @Environment(\.marqueeTheme) private var theme
    @State private var hideBar = false

    func body(content: Content) -> some View {
        content
            .background(theme.surface)
            .containerBackground(.clear, for: .navigation)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarVisibility(hideBar ? .hidden : .automatic, for: .navigationBar)
            .toolbar(hideBar ? .hidden : .automatic, for: .navigationBar)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .onAppear {
                // Deferred — a static `.hidden` is ignored after an active search push.
                hideBar = true
            }
    }
}

extension View {
    func marqueeCanvas() -> some View {
        modifier(MarqueeCanvasModifier())
    }

    func marqueeDetailCanvas() -> some View {
        modifier(MarqueeDetailCanvasModifier())
    }

    /// Tab-root landings (Films / TV).
    /// Large identity lives in the scroll (`LandingIdentityTitle`) so it leaves
    /// with the content — the tab already names the section. Soft system edge
    /// + a light progressive veil (Music / Apple TV) instead of a hard slab.
    func marqueeLandingChrome() -> some View {
        modifier(MarqueeLandingChromeModifier())
    }
}

/// In-scroll section name for Films / TV — leaves with the content.
struct LandingIdentityTitle: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String

    var body: some View {
        Text(title)
            .font(.largeTitle.weight(.bold))
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct MarqueeLandingChromeModifier: ViewModifier {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var veil: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, y in
                let next = min(1, y / 56)
                if abs(next - veil) > 0.02 { veil = next }
            }
            .overlay(alignment: .top) {
                LinearGradient(
                    stops: [
                        .init(color: theme.surface.opacity(0.78 * veil), location: 0),
                        .init(color: theme.surface.opacity(0.36 * veil), location: 0.55),
                        .init(color: theme.surface.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 96)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .animation(reduceMotion ? nil : MarqueeMotion.micro, value: veil)
            }
    }
}
