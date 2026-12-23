import SwiftUI

/// Up to five posters held like a hand of cards. They spread once, the first time you see them.
struct FavouriteFan: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entries: [LibraryEntry]
    @State private var open = Self.spread
    private static var spread = false

    private let size = CGSize(width: 102, height: 153)

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Array(entries.enumerated()), id: \.element.key) { index, entry in
                let angle = (Double(index) - Double(entries.count - 1) / 2) * 14.5
                MediaNavLink(id: Int(entry.id) ?? 0, kind: entry.kind == .movie ? .movie : .tv) {
                    CachedAsyncImage(url: AppConfig.posterURL(path: entry.posterPath), title: entry.title)
                        .frame(width: size.width, height: size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .padding(3.5)
                        .background(theme.ground, in: RoundedRectangle(cornerRadius: 18.5, style: .continuous))
                }
                .posterActions(entry)
                .accessibilityLabel(entry.title)
                // Turns around a point well below the card, like a wrist.
                .rotationEffect(.degrees(open ? angle : 0), anchor: UnitPoint(x: 0.5, y: 2.1))
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.72).delay(Double(index) * 0.03), value: open)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 226, alignment: .top)
        .padding(.top, 14)
        .onAppear {
            open = true
            Self.spread = true
        }
    }
}
