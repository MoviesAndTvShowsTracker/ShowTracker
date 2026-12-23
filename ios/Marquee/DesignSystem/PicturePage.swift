import SwiftUI

/// A page under a full-width picture. Scroll and the bar takes over with the name in it.
struct PicturePage<Picture: View, Content: View>: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let height: CGFloat
    let refresh: () async -> Void
    @ViewBuilder var picture: Picture
    @ViewBuilder var content: Content

    @State private var fold = HeaderFold()
    @State private var barHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: height)
                    .overlay { picture }
                    .clipped()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectHidden(true, for: .top)
        .ignoresSafeArea(edges: .top)
        .refreshable { await refresh() }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in fold.scrolled(to: y) }
        .overlay(alignment: .top) {
            FoldedBarGround(fold: fold).frame(height: barHeight).ignoresSafeArea(edges: .top).allowsHitTesting(false)
        }
        .background(theme.ground.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: {
            barHeight = $0
            fold.limit = height - $0
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .principal) { FoldedTitle(title: title, fold: fold) } }
    }
}
