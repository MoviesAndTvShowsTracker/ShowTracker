import SwiftUI

/// A title in a list: wide picture, name, and one line about it.
struct TitleLine: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: TitleRoute
    let name: String
    let posterPath: String?
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            TitleArtImage(title: title, name: name, posterPath: posterPath, size: "w300")
                .frame(width: 88, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).houseText(.row).foregroundStyle(theme.ink)
                Text(detail).houseText(.caption).foregroundStyle(theme.muted).monospacedDigit()
            }
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
