import SwiftUI

struct SectionHeading: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .houseText(.section)
            .foregroundStyle(theme.ink)
            .accessibilityAddTraits(.isHeader)
    }
}
