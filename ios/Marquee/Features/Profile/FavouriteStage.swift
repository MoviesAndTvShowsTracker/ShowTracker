import SwiftUI

/// Your favourites held like a hand of cards, and the ribbon of their colours that turns through them.
/// Both show one number: which favourite is in the middle.
struct FavouriteStage: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let hand: [ProfileModel.Card]
    let newest: String?

    @State private var place = Glide(0)
    /// 1 while the ribbon is held: the stripes swell round the finger.
    @State private var swell = Glide(0)
    @State private var moving = false
    /// The card it's turning to, so fresh data keeps hold of that one and not one it's passing.
    @State private var aimed: String?
    @State private var dealing = false
    @State private var grabbed: (x: CGFloat, place: Double) = (0, 0)
    /// The deck deals itself once, the first time you see it.
    private static var dealt = false

    private static let card = CGSize(width: 132, height: 198)
    /// How far the finger moves to turn one card.
    private static let turn: CGFloat = 78

    var body: some View {
        TimelineView(.animation(paused: !moving)) { time in
            let now = moving ? time.date.timeIntervalSinceReferenceDate : .infinity
            let at = place.value(at: now), near = nearest(at)
            VStack(spacing: 0) {
                fan(at, near)
                // Outer cards hang lower than the middle one; the name reads over them.
                name(near).zIndex(1)
                ribbon(at, swell.value(at: now)).zIndex(1)
            }
            .onChange(of: near) { if moving, !dealing { Haptics.tick() } }
            .onChange(of: time.date) {
                let now = time.date.timeIntervalSinceReferenceDate
                if moving, place.isResting(at: now), swell.isResting(at: now) { moving = false }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: place.target) { aimed = hand.indices.contains(nearest(place.target)) ? hand[nearest(place.target)].id : nil }
        .onAppear(perform: deal)
        // Colours arrive, or a favourite is added: keep holding the same card.
        .onChange(of: hand.map(\.id)) {
            let new = Double(index(of: aimed) ?? index(of: newest) ?? 0)
            if moving { place.move(to: new, at: now) } else { place.hold(new) }
        }
    }

    // MARK: - The hand

    private func fan(_ at: Double, _ near: Int) -> some View {
        ZStack(alignment: .top) {
            ForEach(Array(hand.enumerated()).filter { abs(Double($0.offset) - at) < 3.4 }, id: \.element.id) { index, card in
                let away = Double(index) - at, lift = max(0, 1 - abs(away))
                poster(card, middle: index == near) { aim(index) }
                    .scaleEffect(1 + 0.09 * lift - 0.02 * abs(away), anchor: .center)
                    .offset(y: -14 * lift)
                    // Turns round a point well below the card, like a wrist.
                    .rotationEffect(.degrees(away * 15.5), anchor: UnitPoint(x: 0.5, y: 1.67))
                    .opacity(min(1, (3.4 - abs(away)) * 2))
                    .zIndex(50 - abs(away))
            }
        }
        .padding(.top, 36)
        .frame(maxWidth: .infinity)
        .frame(height: 284, alignment: .top)
        .contentShape(Rectangle())
        .gesture(SidewaysPan(onMove: turnHand))
    }

    @ViewBuilder
    private func poster(_ card: ProfileModel.Card, middle: Bool, bring: @escaping () -> Void) -> some View {
        let picture = CachedAsyncImage(url: AppConfig.posterURL(path: card.entry.posterPath), title: card.entry.title)
            .frame(width: Self.card.width, height: Self.card.height)
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .padding(4)
            .background(theme.ground, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        if middle {
            MediaNavLink(id: Int(card.entry.id) ?? 0, kind: card.entry.kind == .movie ? .movie : .tv) { picture }
                .posterActions(card.entry)
                .accessibilityLabel(card.entry.title)
                .accessibilityIdentifier("middle-card")
        } else {
            Button(action: bring) { picture }.buttonStyle(.plain).accessibilityHidden(true)
        }
    }

    private func name(_ near: Int) -> some View {
        let entry = hand.indices.contains(near) ? hand[near].entry : nil
        return VStack(spacing: 0) {
            // A long title shrinks; the hidden line keeps the ribbon from moving when it does.
            ZStack {
                Text(" ").houseText(.section).accessibilityHidden(true)
                Text(entry?.title ?? "").houseText(.section).foregroundStyle(theme.ink).lineLimit(textSize.isAccessibilitySize ? 3 : 1).accessibilityIdentifier("middle-title")
            }
            Text(entry.map(Self.about) ?? "").houseText(.caption).foregroundStyle(theme.muted).lineLimit(textSize.isAccessibilitySize ? 3 : 1)
        }
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.center)
        // Between the corners of the outer cards, or below them when the words need the whole width.
        .frame(maxWidth: textSize.isAccessibilitySize ? 360 : 256)
        .padding(.horizontal, 20)
        .padding(.top, textSize.isAccessibilitySize ? 36 : 10)
        .frame(maxWidth: .infinity)
        // The card says it already.
        .accessibilityHidden(voiceOver)
    }

    private static func about(_ entry: LibraryEntry) -> String {
        [entry.year.map(String.init), entry.kind == .tv ? "Show" : "Film"].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: - The ribbon

    private func ribbon(_ at: Double, _ swell: Double) -> some View {
        GeometryReader { space in
            Canvas { context, size in
                let wide = size.width / Double(hand.count), reach = 2.2 + 6.8 * swell
                for (index, card) in hand.enumerated() {
                    let away = Double(index) - at
                    let tall = size.height * (0.56 + 0.4 * exp(-away * away / reach))
                    // A hair wider than its share, so no gap shows between two stripes.
                    let stripe = CGRect(x: Double(index) * wide, y: size.height - tall, width: wide + 0.5, height: tall)
                    context.fill(Path(stripe), with: .color(card.colour.map { Color(hex: $0) } ?? theme.soft))
                }
            }
            .contentShape(Rectangle())
            .gesture(SidewaysPan { run(to: $0.x, space.size.width, ended: $0.ended) })
            .onTapGesture { run(to: $0.x, space.size.width, ended: true) }
        }
        .frame(height: 118)
        .padding(.top, 8)
        .accessibilityElement()
        .accessibilityIdentifier("ribbon")
        .accessibilityLabel("Your favourites by colour")
        .accessibilityValue(hand.indices.contains(nearest(place.target)) ? hand[nearest(place.target)].entry.title : "")
        .accessibilityAdjustableAction { move in aim(nearest(place.target) + (move == .increment ? 1 : -1)) }
    }

    // MARK: - Moving

    private var now: TimeInterval { Date.timeIntervalSinceReferenceDate }
    private var last: Int { max(0, hand.count - 1) }
    private func nearest(_ place: Double) -> Int { min(last, max(0, Int(place.rounded()))) }
    private func index(of id: String?) -> Int? { hand.firstIndex { $0.id == id } }

    private func deal() {
        let start = index(of: aimed) ?? index(of: newest) ?? 0
        guard !Self.dealt, !reduceMotion, hand.count > 4 else { return place.hold(Double(start)) }
        Self.dealt = true
        dealing = true
        place.hold(Double(start > hand.count / 2 ? 0 : last))
        place.move(to: Double(start), at: now, spring: Spring(response: 1, dampingRatio: 0.86))
        moving = true
    }

    private func aim(_ index: Int, velocity: Double? = nil) {
        let index = min(last, max(0, index))
        dealing = false
        if reduceMotion { return place.hold(Double(index)) }
        place.move(to: Double(index), at: now, velocity: velocity)
        moving = true
    }

    private func turnHand(_ touch: SidewaysPan.Touch) {
        moving = true
        dealing = false
        if touch.began { grabbed = (touch.x, place.value(at: now)) }
        let here = grabbed.place - (touch.x - grabbed.x) / Self.turn
        guard touch.ended else { return place.hold(min(Double(last) + 0.4, max(-0.4, here))) }
        let speed = -touch.speed / Self.turn
        aim(Glide.landing(from: here, velocity: speed, in: 0...last), velocity: speed)
    }

    private func run(to x: CGFloat, _ width: CGFloat, ended: Bool) {
        let under = x / max(1, width) * Double(hand.count) - 0.5
        aim(nearest(under))
        if !reduceMotion, !ended { place.move(to: min(Double(last), max(0, under)), at: now) }
        if !reduceMotion { swell.move(to: ended ? 0 : 1, at: now) }
        moving = true
    }
}
