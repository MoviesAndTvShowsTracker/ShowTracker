import SwiftUI
import UIKit

/// Every title as a wall of posters. Pinch to go from twelve across to two.
/// A collection view underneath, because it recycles tiles.
struct PosterWall<Header: View>: UIViewRepresentable {
    let items: [WallItem]
    @Binding var zoom: WallZoom
    /// Changing this shows a different list: start again at the top.
    let list: AnyHashable
    let onOpen: (WallItem, UIView) -> Void
    let menu: (WallItem) -> UIMenu?
    /// Pull down to run this.
    var refresh: (@MainActor () async -> Void)?
    /// Scrolls away with the posters.
    @ViewBuilder let header: Header

    static var margin: CGFloat { 16 }

    func makeCoordinator() -> WallCoordinator { WallCoordinator() }

    func makeUIView(context: Context) -> WallCollectionView {
        let wall = context.coordinator.makeWall()
        context.coordinator.host.rootView = hosted(context)
        update(context)
        return wall
    }

    func updateUIView(_ wall: WallCollectionView, context: Context) {
        context.coordinator.host.rootView = hosted(context)
        update(context)
    }

    private func hosted(_ context: Context) -> AnyView {
        // Only what the header reads. Copying everything from inside a tab hides its buttons from VoiceOver.
        AnyView(
            header
                .environment(\.marqueeTheme, context.environment.marqueeTheme)
                .environment(\.dynamicTypeSize, context.environment.dynamicTypeSize)
                .environment(context.environment[AppRouter.self])
        )
    }

    private func update(_ context: Context) {
        let wall = context.coordinator
        wall.theme = context.environment.marqueeTheme
        wall.calm = context.environment.accessibilityReduceMotion
        wall.onOpen = onOpen
        wall.menu = menu
        wall.refresh = refresh
        wall.onZoom = { zoom = $0 }
        wall.show(items, list: list, zoom: zoom)
    }
}

/// Tells its owner about size changes, before it draws.
final class WallCollectionView: UICollectionView {
    var onLayout: (() -> Void)?
    weak var pinch: UIPinchGestureRecognizer?

    override func layoutSubviews() {
        onLayout?()
        super.layoutSubviews()
    }
}
