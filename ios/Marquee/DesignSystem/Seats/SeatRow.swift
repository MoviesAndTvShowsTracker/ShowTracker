import SwiftUI

/// A rating, wherever one is shown: five small seats.
struct SeatRow: View {
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1
    let rating: Double
    var size: CGFloat = 12

    init(rating: Double, size: CGFloat = 12) {
        self.rating = rating
        self.size = size
    }

    var body: some View {
        HStack(spacing: size * scale * 2.5 / 12) {
            ForEach(0..<5, id: \.self) { index in
                SeatView(fill: SeatScale.fill(seat: index, rating: rating))
                    .frame(width: size * scale)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SeatScale.spoken(rating))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        ForEach([0, 0.5, 3, 4.5, 5], id: \.self) { SeatRow(rating: $0) }
        SeatRow(rating: 3.5, size: 24)
    }
    .marqueeTheme()
}
