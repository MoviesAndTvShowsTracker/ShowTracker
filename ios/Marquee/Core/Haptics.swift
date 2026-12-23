import CoreHaptics
import UIKit

/// Marquee's own set of touches (spec section 9). One switch in Settings turns them all off.
@MainActor
enum Haptics {
    private static let selection = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()
    private static var limiter = TickLimiter()

    /// Call on touch-down, so the first one lands on time.
    static func prepare() {
        guard enabled else { return }
        selection.prepare()
        soft.prepare()
        _ = readyEngine()
    }

    /// Each step of a dial, season, zoom level or half seat.
    static func tick() {
        guard enabled, limiter.allow(at: CACurrentMediaTime()) else { return }
        selection.selectionChanged()
    }

    /// A pick, favourite or watchlist change.
    static func seat() {
        guard enabled else { return }
        soft.impactOccurred()
    }

    /// Something entered the diary.
    static func thud() { play(thudEvents(at: 0)) }

    /// A season finished.
    static func ripple() {
        play([(0, 0.4), (0.09, 0.6), (0.18, 0.9)].map { transient(at: $0.0, intensity: $0.1, sharpness: 0.5) })
    }

    /// The import finished.
    static func fullHouse() {
        let swell = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [.init(relativeTime: 0, value: 0.2), .init(relativeTime: 0.9, value: 0.8), .init(relativeTime: 0.95, value: 1)],
            relativeTime: 0
        )
        play([continuous(at: 0, duration: 0.9, intensity: 1, sharpness: 0.2)] + thudEvents(at: 0.95), curves: [swell])
    }

    static func error() {
        guard enabled else { return }
        notify.notificationOccurred(.error)
    }

    // House: remove in Task 36.
    static func light() { tick() }
    static func medium() { seat() }
    static func success() { thud() }

    // MARK: - Patterns

    private static var engine: CHHapticEngine?

    private static func readyEngine() -> CHHapticEngine? {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            engine?.playsHapticsOnly = true
        }
        do {
            try engine?.start()
        } catch {
            engine = nil
        }
        return engine
    }

    private static func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) {
        guard enabled else { return }
        guard let engine = readyEngine(),
              let pattern = try? CHHapticPattern(events: events, parameterCurves: curves),
              let player = try? engine.makePlayer(with: pattern),
              (try? player.start(atTime: CHHapticTimeImmediate)) != nil
        else {
            heavy.impactOccurred()
            return
        }
    }

    private static func thudEvents(at time: TimeInterval) -> [CHHapticEvent] {
        [
            transient(at: time, intensity: 1, sharpness: 0.15),
            continuous(at: time, duration: 0.08, intensity: 0.5, sharpness: 0.1),
        ]
    }

    private static func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: values(intensity, sharpness), relativeTime: time)
    }

    private static func continuous(at time: TimeInterval, duration: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: values(intensity, sharpness), relativeTime: time, duration: duration)
    }

    private static func values(_ intensity: Float, _ sharpness: Float) -> [CHHapticEventParameter] {
        [.init(parameterID: .hapticIntensity, value: intensity), .init(parameterID: .hapticSharpness, value: sharpness)]
    }

    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: "marquee.haptics") as? Bool ?? true
    }
}
