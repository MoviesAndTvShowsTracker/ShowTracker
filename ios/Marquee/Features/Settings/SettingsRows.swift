import SwiftUI

/// Rows that belong together, under a heading.
struct SettingsGroup<Content: View>: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { theme.line.frame(height: 1).padding(.leading, 52) }
                        row
                    }
                }
            }
            .background(theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }
}

struct SettingsRow: View {
    @Environment(\.marqueeTheme) private var theme
    let symbol: String
    let title: String
    var value: String?
    /// Off for a row that does something here instead of going somewhere.
    var leads = true

    init(_ title: String, _ symbol: String, value: String? = nil, leads: Bool = true) {
        (self.title, self.symbol, self.value, self.leads) = (title, symbol, value, leads)
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(theme.ink).frame(width: 24).accessibilityHidden(true)
            Text(title).houseText(.row).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if let value { Text(value).houseText(.body).foregroundStyle(theme.muted) }
            if leads { Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
