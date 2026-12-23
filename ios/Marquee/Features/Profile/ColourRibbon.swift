import SwiftUI

/// Your favourites as stripes, red round to purple.
struct ColourRibbon: View {
    let colours: [UInt32]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(colours.enumerated()), id: \.offset) { _, rgb in
                Color(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
            }
        }
        .frame(height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }
}
