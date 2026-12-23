import CoreTransferable
import SwiftUI

enum ShareLook: String, CaseIterable, Identifiable {
    case night, day, photo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .night: "Night"
        case .day: "Day"
        case .photo: "On a photo"
        }
    }

    fileprivate var ground: Color? { self == .photo ? nil : theme.ground }

    var theme: MarqueeTheme {
        switch self {
        case .night: .night
        case .day: Self.apricot
        case .photo: Self.clear
        }
    }

    /// The day stage, with empty seats that show up on it.
    private static let apricot = room(.stage(.light), off: Color(hex: 0xF39D84))
    private static let clear = room(.night, ink: .white, muted: Color(hex: 0xFFE9E2), off: .white.opacity(0.3))

    private static func room(_ base: MarqueeTheme, ink: Color? = nil, muted: Color? = nil, off: Color) -> MarqueeTheme {
        MarqueeTheme(ground: base.ground, soft: base.soft, line: base.line, ink: ink ?? base.ink, muted: muted ?? base.muted,
                     fill: base.fill, onFill: base.onFill, seat: base.seat, seatOff: off, tint: base.tint)
    }

    /// Short nights to long ones.
    fileprivate var ramp: [Color] {
        self == .day ? [0xEE8A76, 0xE2604C, 0xD8412F, 0xA3263A, 0x6B1230].map { Color(hex: $0) } : SeatHouse.onVelvet
    }
}

/// The picture you share: a small cinema, 1080 by 1920. What you watched is on the screen and your seats are lit.
struct SharePictureView: View {
    let picture: SharePicture
    let look: ShareLook
    /// The still, or the posters in the order the picture asks for them.
    var images: [UIImage] = []
    var photo: UIImage?
    var together = true
    /// False only for the moment before the seats light up in the preview.
    var lit = true

    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        let theme = look.theme
        ZStack(alignment: .topLeading) {
            ground
            scene
            words
            HStack(spacing: 13) {
                HouseMark(size: 28, palette: look == .day ? .day : .night)
                Text("Marquee").font(Self.font(19)).tracking(-0.5).foregroundStyle(theme.ink)
            }
            .frame(height: 30)
            .offset(x: 30, y: 584)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .clipped()
        .environment(\.marqueeTheme, theme)
        .environment(\.layoutDirection, .leftToRight)
        .dynamicTypeSize(.large)
    }

    private static func font(_ size: CGFloat, _ weight: String = "ExtraBold") -> Font { .custom("Figtree-\(weight)", fixedSize: size) }

    // MARK: - Parts

    @ViewBuilder
    private var ground: some View {
        if let ground = look.ground {
            ground
        } else if let photo {
            Image(uiImage: photo).resizable().scaledToFill().frame(width: Self.size.width, height: Self.size.height).clipped()
            // Words have to read over any photo, even a white one.
            LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .black.opacity(0.28), location: 0.35),
                                   .init(color: .black.opacity(0.72), location: 0.8), .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder
    private var scene: some View {
        switch picture.scene {
        case .rating(let seats):
            screen
            let places = ShareSeats.place(seats.count)
            emptyRows(above: places)
            ForEach(places.indices, id: \.self) { index in
                seat(places[index], index) { SeatShape().fill(look.theme.seatOff) } light: { SeatShape(fill: seats[index]).fill(look.theme.seat) }
            }
        case .episodes(let seats):
            screen
            let places = ShareSeats.place(seats.count), pair = together && picture.partner != nil
            emptyRows(above: places)
            ForEach(places.indices, id: \.self) { index in
                let one = seats[index]
                seat(places[index], index) { SeatShape().fill(look.theme.seatOff) } light: {
                    if pair {
                        if one.you { SeatShape(fill: 0.485).fill(look.theme.seat) }
                        if one.them { SeatShape(fill: 0.485).fill(look.theme.fill).scaleEffect(x: -1) }
                    } else if one.you {
                        SeatShape().fill(look.theme.seat)
                    }
                }
            }
        case .nights(let house, let range):
            nights(house, range)
        case .posters:
            fan
        }
    }

    /// The still, with the curved bottom edge of a cinema screen.
    @ViewBuilder
    private var screen: some View {
        if look != .photo {
            ZStack {
                look.theme.soft
                if let still = images.first { Image(uiImage: still).resizable().scaledToFill() }
            }
            .frame(width: Self.size.width, height: 310)
            .clipShape(ScreenShape())
        }
    }

    @ViewBuilder
    private func emptyRows(above places: [ShareSeats.Place]) -> some View {
        if look != .photo {
            let space = ShareSeats.top(places) - 322
            let rows: [(count: Int, width: Double, bottom: Double, light: Double)] = space > 84
                ? [(8, 35, 6, 1), (11, 24, 50, 0.5)] : space > 34 ? [(11, 24, 6, 0.5)] : []
            ForEach(rows.indices, id: \.self) { row in
                let one = rows[row], y = ShareSeats.top(places) - one.bottom - one.width / 2
                ForEach(0..<one.count, id: \.self) { seat in
                    let away = Double(seat) - Double(one.count - 1) / 2, u = away / (Double(one.count - 1) / 2)
                    SeatShape().fill(look.theme.seatOff.opacity(one.light))
                        .frame(width: one.width, height: one.width / SeatShape.aspect)
                        .rotationEffect(.degrees(-u * 7))
                        .position(x: 180 + away * one.width * 1.2, y: y + 6 - 15 * u * u)
                }
            }
        }
    }

    private func seat(_ place: ShareSeats.Place, _ index: Int, @ViewBuilder off: () -> some View, @ViewBuilder light: () -> some View) -> some View {
        ZStack {
            off()
            // They light one after another, however many there are.
            light().scaleEffect(lit ? 1 : 0.6, anchor: .bottom).opacity(lit ? 1 : 0)
                .animation(MarqueeMotion.seat.delay(0.12 + min(0.07 * Double(index), 0.9)), value: lit)
        }
        .frame(width: place.box.width, height: place.box.height)
        .rotationEffect(.degrees(place.turn))
        .position(x: place.box.midX, y: place.box.midY)
    }

    private func nights(_ house: HouseNights, _ range: StatsRangeKey) -> some View {
        Canvas { context, size in
            let plan = SeatPlan(house, range, .calendar, size)
            let top = house.top, topMonth = house.months.map(\.minutes).max() ?? 0
            for (index, frame) in plan.frames.enumerated() where frame.alpha > 0.02 {
                guard let seat = house.seat(index) else { continue }
                let level = HouseNights.level(seat.minutes, top: index < house.nights.count ? top : topMonth)
                context.opacity = seat.future ? 0.45 : 1
                context.fill(SeatHouse.seat(frame.rect), with: .color(level.map { look.ramp[$0] } ?? look.theme.seatOff))
            }
            context.opacity = 1
            for label in plan.labels {
                context.draw(Text(label.text).font(Self.font(12, "SemiBold")).foregroundStyle(look.theme.muted), at: CGPoint(x: label.x, y: label.y))
            }
        }
        .frame(width: 340, height: 356)
        .offset(x: 10, y: 98)
    }

    private var fan: some View {
        // Two or four have no middle, so the whole hand moves over half a card.
        let middle = min(images.count, 5) % 2 == 0 ? 0.5 : 0
        return ForEach(Array(images.prefix(5).enumerated()).reversed(), id: \.offset) { index, poster in
            // 0 in the middle, then left and right in turn.
            let away = Double((index + 1) / 2) * (index % 2 == 0 ? 1 : -1) + middle
            Image(uiImage: poster).resizable().scaledToFill()
                .frame(width: 154, height: 231)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(4)
                .background(look.ground ?? .white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .rotationEffect(.degrees(away * 6.4), anchor: UnitPoint(x: 0.5, y: 2.7))
                .position(x: 180, y: 272)
                .scaleEffect(lit ? 1 : 0.94).opacity(lit ? 1 : 0)
                .animation(MarqueeMotion.settle.delay(0.08 * Double(4 - index)), value: lit)
        }
    }

    // MARK: - Words

    @ViewBuilder
    private var words: some View {
        let theme = look.theme, line = picture.words(together: together)
        if let big = picture.big {
            text(picture.title, 37, theme.ink).frame(width: 300, height: 46, alignment: .bottomLeading).offset(x: 30, y: 38)
            text(big, 58, theme.fill).frame(width: 300, height: 66, alignment: .bottomLeading).offset(x: 30, y: 474)
        } else {
            // A long one is set smaller, so its letters aren't squeezed.
            text(picture.title, picture.title.count > 34 ? 22 : picture.title.count > 17 ? 27 : 37, theme.ink, lines: 2).frame(width: 300, height: 56, alignment: .bottomLeading).offset(x: 30, y: 487)
        }
        Text(line).font(Self.font(17, "SemiBold")).foregroundStyle(theme.muted).lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 300, height: 22, alignment: .leading).offset(x: 30, y: 544)
    }

    private func text(_ words: String, _ size: CGFloat, _ colour: Color, lines: Int = 1) -> some View {
        Text(words).font(Self.font(size)).tracking(-size * 0.038).foregroundStyle(colour).lineLimit(lines).minimumScaleFactor(0.45)
    }

    // MARK: - Out of the app

    private var seeThrough: Bool { look == .photo && photo == nil }

    @MainActor
    func image() -> UIImage? {
        var whole = self
        whole.lit = true
        let renderer = ImageRenderer(content: whole)
        renderer.scale = 3
        renderer.isOpaque = !seeThrough
        return renderer.uiImage
    }

    @MainActor
    func png() -> Data? { image()?.pngData() }

    /// The see-through one without the empty space where the screen would be.
    @MainActor
    func sticker() -> UIImage? {
        let top: CGFloat = switch picture.scene {
        case .rating, .episodes: ShareSeats.top(ShareSeats.place(seatCount)) - 8
        case .nights: 30
        case .posters: 160
        }
        return image()?.cgImage?.cropping(to: CGRect(x: 0, y: top * 3, width: Self.size.width * 3, height: (Self.size.height - top) * 3)).map { UIImage(cgImage: $0) }
    }

    private var seatCount: Int {
        switch picture.scene {
        case .rating(let seats): seats.count
        case .episodes(let seats): seats.count
        default: 0
        }
    }
}

/// Drawn only when somewhere asks for it, so it's never an old one.
struct SharedImage: Transferable {
    let name: String
    let png: @MainActor @Sendable () -> Data?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { shared in
            guard let data = await shared.png() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName { $0.name }
    }
}

private struct ScreenShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.maxX, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 22))
            path.addQuadCurve(to: CGPoint(x: 0, y: rect.maxY - 22), control: CGPoint(x: rect.midX, y: rect.maxY + 22))
            path.closeSubpath()
        }
    }
}
