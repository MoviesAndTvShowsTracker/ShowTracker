import SwiftUI

/// Tonight, in other years.
struct OtherYearsView: View {
    @Environment(\.marqueeTheme) private var theme
    let items: [StatsOtherYear]

    var body: some View {
        let line = OtherYears.line()
        VStack(alignment: .leading, spacing: 16) {
            Text("Tonight, in other years").houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(items, id: \.date) { item in
                        MediaNavLink(id: Int(item.id ?? "") ?? 0, kind: item.kind == "tv" ? .tv : .movie) {
                            HStack(spacing: 13) {
                                CachedAsyncImage(url: AppConfig.posterURL(path: item.poster), title: item.title)
                                    .frame(width: 76, height: 114)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title ?? "").houseText(.row).foregroundStyle(theme.ink).lineLimit(2)
                                    Text(line(item)).houseText(.caption).foregroundStyle(theme.muted).lineLimit(3)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in items.count == 1 ? width - 40 : min(280, width * 0.68) }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 32)
    }
}
