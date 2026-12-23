import SwiftUI
import UIKit

/// Geometry shared with the static launch screen (`UILaunchScreen` → `LaunchMark`).
enum LaunchMetrics {
    /// `HouseMark(size:)` that matches `LaunchMark`, which is 144 x 80 points.
    static let markSize: CGFloat = 96

    /// The logo's screen, measured from the middle of the display. The app opens through it.
    static var screenOffset: CGFloat {
        (HouseMarkGeometry.screen.midY - HouseMarkGeometry.bounds.midY) * markSize / 120
    }
    static var screenSize: CGSize {
        CGSize(width: HouseMarkGeometry.screen.width * markSize / 120, height: HouseMarkGeometry.screen.height * markSize / 120)
    }

    /// What iOS drew the static frame with — the system appearance, not the app's
    /// forced Light/Dark preference (a window override doesn't reach the screen).
    @MainActor
    static var systemStyle: UIUserInterfaceStyle {
        let scene = UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene
        return scene?.screen.traitCollection.userInterfaceStyle ?? .light
    }

    @MainActor
    static var launchBackground: Color {
        let ui = UIColor(named: "LaunchBackground") ?? .systemBackground
        return Color(uiColor: ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: systemStyle)))
    }
}

/// Full-bleed launch colour, pixel-matched to the static frame. Sits beneath the
/// app while the reveal window grows, then is removed.
struct LaunchSplashBackground: View {
    @State private var color = LaunchMetrics.launchBackground

    var body: some View {
        color.ignoresSafeArea()
    }
}

/// The logo exactly where iOS drew it. Its seats light from the middle outwards,
/// then it steps aside as the app opens through its screen.
struct LaunchSplashView: View {
    var revealed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = 0.0

    var body: some View {
        HouseMark(size: LaunchMetrics.markSize, lit: lit, palette: LaunchMetrics.systemStyle == .dark ? .night : .day)
            .scaleEffect(revealed && !reduceMotion ? 1.5 : 1)
            .opacity(revealed ? 0 : 1)
            .animation(.easeOut(duration: 0.12), value: revealed)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Marquee")
            .accessibilityIdentifier("launch.splash")
            .accessibilityHidden(revealed)
            .onAppear {
                withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.lights) { lit = 1 }
            }
    }
}

/// Keeps the app's view structure identical in every launch phase. Branching here
/// (e.g. dropping a mask once settled) gives the whole app a new identity, which
/// remounts every screen and throws away its state mid-load.
struct LaunchRevealMask: ViewModifier {
    var revealed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.scaleEffect(revealed || reduceMotion ? 1 : 1.04)
    }
}

/// The launch colour above the app with a window cut out of it, growing from
/// under the logo's screen to past the display's corners. Removed once settled;
/// it's a sibling of the app, so removing it never remounts anything.
struct LaunchRevealCover: View {
    var revealed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                LaunchSplashBackground()
                    .opacity(revealed ? 0 : 1)
            } else {
                LaunchSplashBackground()
                    .mask {
                        GeometryReader { geo in
                            let full = hypot(geo.size.width, geo.size.height) * 1.05
                            // Starts just inside the logo's screen so nothing peeks around it.
                            let start = LaunchMetrics.screenSize
                            let width = revealed ? full : start.width - 2
                            let height = revealed ? full : start.height - 2
                            Rectangle()
                                .overlay {
                                    RoundedRectangle(cornerRadius: revealed ? full * 0.2 : height / 2)
                                        .frame(width: width, height: height)
                                        .position(
                                            x: geo.size.width / 2,
                                            y: geo.size.height / 2 + (revealed ? 0 : LaunchMetrics.screenOffset)
                                        )
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                        }
                        .ignoresSafeArea()
                    }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
