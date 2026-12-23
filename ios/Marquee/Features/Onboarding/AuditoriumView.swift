import SwiftUI

/// The colours of the room with its lights up. Welcome and the import share them.
struct RoomColours {
    let ground: Color
    let ink: Color
    let seat: Color
    let lit: Color
    let screen: Color

    static func of(_ scheme: ColorScheme) -> RoomColours { scheme == .dark ? night : day }

    private static let day = RoomColours(ground: Color(hex: 0xFFB8A0), ink: Color(hex: 0x3D0A1B), seat: Color(hex: 0xF79F84), lit: Color(hex: 0xD8412F), screen: Color(hex: 0x6B1230))
    private static let night = RoomColours(ground: Color(hex: 0x4A0C22), ink: Color(hex: 0xFFEEE7), seat: Color(hex: 0x661730), lit: Color(hex: 0xFF5C43), screen: Color(hex: 0xFFB8A0))
}

/// How bright each seat is, and what it's on its way to.
@MainActor
@Observable
final class HouseLights {
    /// The room is still, so nothing needs drawing.
    private(set) var resting = true

    @ObservationIgnored private var from: [Double]
    @ObservationIgnored private var to: [Double]
    @ObservationIgnored private var since: [TimeInterval]
    @ObservationIgnored private var rippled = -Double.infinity
    @ObservationIgnored private var rest: Task<Void, Never>?
    private let rows: [Int]

    static let fade = 0.35
    private static let rowDelay = 0.07, bump = 0.5

    init(_ math: AuditoriumMath) {
        rows = math.seats.map(\.row)
        from = .init(repeating: 0, count: rows.count)
        to = from
        since = .init(repeating: -.infinity, count: rows.count)
    }

    func isLit(_ seat: Int) -> Bool { to[seat] > 0.5 }

    func set(_ seat: Int, lit: Bool, animated: Bool = true) {
        let now = Date.timeIntervalSinceReferenceDate
        from[seat] = animated ? settled(seat, now) : (lit ? 1 : 0)
        to[seat] = lit ? 1 : 0
        since[seat] = now
        wake(for: Self.fade)
    }

    /// One wave of light from the screen to the back row.
    func ripple() {
        rippled = Date.timeIntervalSinceReferenceDate
        wake(for: Double(rows.last ?? 0) * Self.rowDelay + Self.bump)
    }

    func level(_ seat: Int, _ now: TimeInterval) -> Double {
        let wave = (now - rippled - Double(rows[seat]) * Self.rowDelay) / Self.bump
        return max(settled(seat, now), (0...1).contains(wave) ? sin(wave * .pi) * 0.85 : 0)
    }

    private func settled(_ seat: Int, _ now: TimeInterval) -> Double {
        let t = min(max((now - since[seat]) / Self.fade, 0), 1)
        return from[seat] + (to[seat] - from[seat]) * t * (2 - t)
    }

    private func wake(for seconds: Double) {
        resting = false
        rest?.cancel()
        rest = Task {
            try? await Task.sleep(for: .seconds(seconds + 0.1))
            if !Task.isCancelled { resting = true }
        }
    }
}

/// A room of seats that light up. `lit` is the share that are on, 0 to 1.
struct AuditoriumView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lit: Double
    let interactive: Bool
    @State private var lights = HouseLights(Self.math)
    @State private var last: Int?
    @State private var touched = false
    @State private var shown = 0

    private static let math = AuditoriumMath()
    private static let order = math.order(from: .shuffled(seed: 7))

    init(lit: Double, interactive: Bool = false) {
        self.lit = lit
        self.interactive = interactive
    }

    var body: some View {
        let colours = RoomColours.of(scheme), box = AuditoriumMath.bounds
        GeometryReader { space in
            let scale = space.size.width / box.width
            TimelineView(.animation(paused: lights.resting)) { time in
                Canvas { context, _ in
                    let now = lights.resting ? .infinity : time.date.timeIntervalSinceReferenceDate
                    context.scaleBy(x: scale, y: scale)
                    context.translateBy(x: -box.minX, y: -box.minY)
                    context.fill(Path(roundedRect: CGRect(x: -44, y: -26, width: 88, height: 11), cornerRadius: 5.5), with: .color(colours.screen))
                    for (index, path) in Self.paths.enumerated() {
                        let level = lights.level(index, now)
                        if level < 1 { context.fill(path, with: .color(colours.seat)) }
                        if level > 0 { context.fill(path, with: .color(colours.lit.opacity(level))) }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(sweep(scale), isEnabled: interactive)
        }
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .accessibilityHidden(true)
        .onAppear { light(animated: false) }
        .onChange(of: lit) { light(animated: true) }
        .task {
            guard interactive, !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled, !touched { lights.ripple() }
        }
    }

    private static let paths: [Path] = math.seats.map { seat in
        let size = AuditoriumMath.seatSize
        return Path(roundedRect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), cornerRadius: AuditoriumMath.corner, style: .continuous)
            .applying(CGAffineTransform(translationX: seat.centre.x, y: seat.centre.y).rotated(by: seat.angle * .pi / 180))
    }

    private func light(animated: Bool) {
        let wanted = Int((Double(Self.order.count) * min(max(lit, 0), 1)).rounded())
        for place in min(shown, wanted)..<max(shown, wanted) { lights.set(Self.order[place], lit: wanted > shown, animated: animated && !reduceMotion) }
        shown = wanted
    }

    private func sweep(_ scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch in
                touched = true
                let box = AuditoriumMath.bounds
                let seat = Self.math.seat(at: CGPoint(x: touch.location.x / scale + box.minX, y: touch.location.y / scale + box.minY))
                guard seat != last else { return }
                last = seat
                if let seat {
                    lights.set(seat, lit: !lights.isLit(seat))
                    Haptics.tick()
                }
            }
            .onEnded { _ in last = nil }
    }
}
