import SwiftUI

/// Three posters across, with names. Asks for more before you reach the end.
struct PosterGrid: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    let items: [MediaItem]
    let caption: (MediaItem) -> String
    var onOpen: (MediaItem) -> Void = { _ in }
    let onNearEnd: () -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: textSize.isAccessibilitySize ? 2 : 3), spacing: 18) {
            ForEach(Array(items.enumerated()), id: \.element.key) { index, item in
                MediaNavLink(id: item.id, kind: item.kind) {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear
                            .aspectRatio(2 / 3, contentMode: .fit)
                            .overlay { CachedAsyncImage(url: AppConfig.posterURL(path: item.poster_path), title: item.displayTitle) }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding(.bottom, 6)
                        Text(item.displayTitle).houseText(.caption).foregroundStyle(theme.ink).lineLimit(1)
                        Text(caption(item)).houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
                .simultaneousGesture(TapGesture().onEnded { onOpen(item) })
                .catalogQuickActions(item, kind: item.kind)
                .onAppear { if BrowseModel.wantsMore(at: index, of: items.count) { onNearEnd() } }
            }
        }
        .padding(.horizontal, 20)
    }
}
