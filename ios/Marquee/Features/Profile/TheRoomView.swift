import SwiftUI

/// Your posters piled up by how far you are from everyone else. Slide across them.
struct TheRoomView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    let room: TheRoom
    /// By title, so a new rating doesn't move you to another film.
    @State private var chosen: String?
    @State private var landed = false

    private static let height: CGFloat = 214

    var body: some View {
        let at = room.seats.firstIndex { $0.id == chosen } ?? room.boldest
        VStack(alignment: .leading, spacing: 4) {
            Text(room.title).houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            Text(room.line).houseText(.body).foregroundStyle(theme.muted)
            piles(at).frame(height: Self.height).padding(.top, 14)
            HStack {
                Text("You liked it less")
                Spacer()
                Text("You liked it more")
            }
            .houseText(.caption).foregroundStyle(theme.muted).accessibilityHidden(true)
            detail(room.seats[at]).padding(.top, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 32)
    }

    private func piles(_ at: Int) -> some View {
        GeometryReader { space in
            let column = min(space.size.width / CGFloat(TheRoom.edge * 2 + 1), 34)
            ZStack(alignment: .topLeading) {
                theme.line.frame(width: 2).position(x: space.size.width / 2, y: Self.height / 2)
                ForEach(Array(room.seats.enumerated()), id: \.element.id) { index, seat in
                    let on = index == at, spot = spot(seat, column, space.size.width)
                    CachedAsyncImage(url: AppConfig.posterURL(path: seat.entry.posterPath, size: "w185"))
                        .frame(width: column - 2, height: (column - 2) * 1.5)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .scaleEffect(on ? 1.9 : 1, anchor: .bottom)
                        .animation(reduceMotion ? nil : MarqueeMotion.seat, value: on)
                        // Grown at the edge, it leans in rather than being cut.
                        .position(x: on ? min(max(spot.x, column * 0.95), space.size.width - column * 0.95) : spot.x, y: spot.y)
                        // They drop in from above, the first time you get here.
                        .offset(y: landed || reduceMotion ? 0 : -Self.height - 120)
                        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.72).delay(Double((index * 7919) % 100) / 100 * 0.3), value: landed)
                        .zIndex(on ? 999 : Double(seat.row))
                }
            }
            .contentShape(Rectangle())
            .gesture(SidewaysPan { choose(CGPoint(x: $0.x, y: $0.y), column, space.size.width) })
            .onTapGesture { choose($0, column, space.size.width) }
        }
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
        .onScrollVisibilityChange(threshold: 0.4) { if $0 { landed = true } }
        .accessibilityElement()
        .accessibilityIdentifier("room")
        .accessibilityLabel("Your ratings, from liked less than everyone to liked more")
        .accessibilityValue(room.seats[at].entry.title)
        .accessibilityAdjustableAction { move in
            let order = room.seats.indices.sorted { (room.seats[$0].column, room.seats[$0].row) < (room.seats[$1].column, room.seats[$1].row) }
            let place = order.firstIndex(of: at) ?? 0
            chosen = room.seats[order[min(order.count - 1, max(0, place + (move == .increment ? 1 : -1)))]].id
        }
    }

    /// The middle of a poster. Deep piles overlap like a stack of tickets.
    private func spot(_ seat: TheRoom.Seat, _ column: CGFloat, _ width: CGFloat) -> CGPoint {
        let tall = (column - 2) * 1.5, step = min(tall + 2, (Self.height - tall * 1.9) / CGFloat(max(1, room.deepest - 1)))
        return CGPoint(x: width / 2 + CGFloat(seat.column) * column, y: Self.height - tall / 2 - CGFloat(seat.row) * step)
    }

    private func choose(_ point: CGPoint, _ column: CGFloat, _ width: CGFloat) {
        func away(_ index: Int) -> CGFloat { let spot = spot(room.seats[index], column, width); return hypot(spot.x - point.x, spot.y - point.y) }
        guard let near = room.seats.indices.min(by: { away($0) < away($1) }), room.seats[near].id != chosen else { return }
        Haptics.tick()
        chosen = room.seats[near].id
    }

    private func detail(_ seat: TheRoom.Seat) -> some View {
        MediaNavLink(id: Int(seat.entry.id) ?? 0, kind: seat.entry.kind == .tv ? .tv : .movie) {
            HStack(spacing: 14) {
                CachedAsyncImage(url: AppConfig.posterURL(path: seat.entry.posterPath), title: seat.entry.title)
                    .frame(width: 60, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    Text(seat.entry.title).houseText(.row).foregroundStyle(theme.ink).lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    score("You", seat.mine, seat.mine.formatted())
                    score("Everyone", seat.everyone, seat.everyone.formatted(.number.precision(.fractionLength(1))))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 90)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(seat.entry.title). You gave it \(seat.mine.formatted()) out of 5. Everyone gives it \(seat.everyone.formatted(.number.precision(.fractionLength(1)))).")
        }
    }

    private func score(_ who: String, _ rating: Double, _ words: String) -> some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 9))
        return layout {
            SeatRow(rating: rating, size: 13)
            Text("\(who), \(words)").houseText(.caption).foregroundStyle(theme.muted)
        }
    }
}
