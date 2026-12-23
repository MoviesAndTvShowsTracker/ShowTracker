import SwiftUI

/// A seat for every night. Change the question and the same seats walk to new places.
struct SeatHouse: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.legibilityWeight) private var weight
    let house: HouseNights
    let range: StatsRangeKey
    let order: SeatOrder
    /// The seat being read, as a place in `SeatPlan.frames`.
    @Binding var touched: Int?
    /// The big one in Stats: brighter is longer, and each seat can be read. The small copy on You is just a picture.
    let velvet: Bool

    @State private var plan: SeatPlan?
    @State private var from: [SeatPlan.Frame] = []
    @State private var start = -Double.infinity
    @State private var arriving = false
    @State private var moving = false
    @State private var size = CGSize.zero

    private static let spring = Spring(response: 0.5, dampingRatio: 0.74)
    private static let longest = 1.9

    var body: some View {
        TimelineView(.animation(paused: !moving)) { time in
            let now = moving ? time.date.timeIntervalSinceReferenceDate : .infinity
            Canvas { context, _ in draw(&context, now) }
                .onChange(of: time.date) { if moving, time.date.timeIntervalSinceReferenceDate - start > Self.longest { moving = false } }
        }
        .contentShape(Rectangle())
        .gesture(SidewaysPan { read(CGPoint(x: $0.x, y: $0.y), ended: $0.ended) })
        .onTapGesture { point in
            let seat = plan?.seat(at: point, house)
            touch(seat == touched ? nil : seat)
        }
        .allowsHitTesting(velvet)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
            size = new
            settle(animated: plan == nil)
        }
        .onChange(of: range) { settle(animated: true) }
        .onChange(of: order) { settle(animated: true) }
        // Fresh numbers: same seats, new light.
        .onChange(of: house.nights) { settle(animated: false) }
    }

    private func read(_ point: CGPoint, ended: Bool) {
        if ended { touch(nil) } else if let seat = plan?.seat(at: point, house) { touch(seat) }
    }

    private func touch(_ seat: Int?) {
        guard seat != touched else { return }
        if seat != nil { Haptics.tick() }
        touched = seat
    }

    // MARK: - Moving

    private func settle(animated: Bool) {
        guard size.width > 0 else { return }
        let new = SeatPlan(house, range, order, size), now = Date.timeIntervalSinceReferenceDate
        arriving = plan == nil
        if animated, !reduceMotion {
            from = arriving ? new.frames.map { SeatPlan.Frame(x: $0.x, y: $0.y, width: $0.width * 0.2, height: $0.height * 0.2, alpha: 0) }
                : (plan?.frames.indices.map { frame($0, now) } ?? new.frames)
            start = now
            moving = true
        } else {
            from = new.frames
            start = -.infinity
        }
        touched = nil
        plan = new
    }

    /// The front row sits down first; after that everyone gets up at slightly different moments.
    private func delay(_ index: Int, _ frame: SeatPlan.Frame) -> Double {
        arriving ? hypot(frame.x - size.width / 2, frame.y - size.height) / 700 : Double((index &* 7919) % 100) / 100 * 0.14
    }

    private func frame(_ index: Int, _ now: TimeInterval) -> SeatPlan.Frame {
        guard let plan else { return SeatPlan.Frame(x: 0, y: 0, width: 0, height: 0, alpha: 0) }
        let end = plan.frames[index], gone = now - start
        guard gone < Self.longest, from.indices.contains(index) else { return end }
        let t = gone - delay(index, end)
        return t <= 0 ? from[index] : from[index].mix(end, Self.spring.value(target: 1, time: t))
    }

    // MARK: - Drawing

    private static let onVelvet: [Color] = [0x9C3049, 0xC23A45, 0xFF5C43, 0xFF9A80, 0xFFD9CB].map { Color(hex: $0) }
    private static let onPaper: [Color] = [0xF6B9AB, 0xEE8A76, 0xD8412F, 0xA3263A, 0x6B1230].map { Color(hex: $0) }

    private func draw(_ context: inout GraphicsContext, _ now: TimeInterval) {
        guard let plan else { return }
        let ramp = velvet || scheme == .dark ? Self.onVelvet : Self.onPaper, empty = velvet ? Color(hex: 0x7D2341) : theme.seatOff
        let top = house.top, topMonth = house.months.map(\.minutes).max() ?? 0
        for index in plan.frames.indices {
            let frame = frame(index, now)
            guard frame.alpha > 0.02, index != touched else { continue }
            let night = index < house.nights.count
            let minutes = night ? house.nights[index].minutes : house.months[index - house.nights.count].minutes
            let future = night ? house.nights[index].future : house.months[index - house.nights.count].future
            let level = HouseNights.level(minutes, top: night ? top : topMonth)
            context.opacity = min(1, frame.alpha) * (future ? 0.45 : 1)
            context.fill(Self.seat(frame.rect), with: .color(level.map { ramp[$0] } ?? empty))
        }
        context.opacity = 1
        // The one you're reading stands up, on top of the rest.
        if let touched, plan.frames.indices.contains(touched) {
            var frame = plan.frames[touched]
            let grow = max(1.12, min(1.5, 20 / max(frame.width, 1)))
            (frame.width, frame.height, frame.y) = (frame.width * grow, frame.height * min(grow, 1.3), frame.y - 3)
            context.fill(Self.seat(frame.rect), with: .color(velvet ? .white : theme.ink))
        }
        if velvet {
            context.opacity = min(1, max(0, (now - start) / 0.25))
            for label in plan.labels {
                context.draw(Text(label.text).font(.custom(weight == .bold ? "Figtree-Bold" : "Figtree-SemiBold", fixedSize: 13)).foregroundStyle(theme.muted), at: CGPoint(x: label.x, y: label.y))
            }
        }
    }

    private static func seat(_ box: CGRect) -> Path {
        let top = min(box.width * 0.42, box.height / 2), foot = min(box.width * 0.26, box.height / 2)
        return Path(roundedRect: box, cornerRadii: RectangleCornerRadii(topLeading: top, bottomLeading: foot, bottomTrailing: foot, topTrailing: top))
    }
}
