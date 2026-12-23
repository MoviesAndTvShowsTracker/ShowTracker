import SwiftUI

/// A drag that starts only when the finger moves sideways, so the page underneath still scrolls.
struct SidewaysPan: UIGestureRecognizerRepresentable {
    struct Touch {
        let x: CGFloat
        let y: CGFloat
        /// Sideways, in points a second.
        let speed: CGFloat
        let began: Bool
        let ended: Bool
    }

    let onMove: (Touch) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let state = recognizer.state
        guard [.began, .changed, .ended, .cancelled, .failed].contains(state) else { return }
        let place = context.converter.localLocation
        onMove(Touch(x: place.x, y: place.y, speed: context.converter.localVelocity?.x ?? 0, began: state == .began,
                     ended: state != .began && state != .changed))
    }
}
