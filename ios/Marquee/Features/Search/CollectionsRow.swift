import SwiftUI

/// Four ways in, each showing three posters of what's inside.
struct CollectionsRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let type: LibraryType
    let region: String
    let model: DiscoverModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfHeader(title: "Collections")
            VStack(spacing: 10) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 10) { ForEach(row, id: \.self, content: link) }
                }
                NavigationLink {
                    MediaBrowseView(kind: type == .shows ? .tv : .movie)
                } label: {
                    Text(type == .shows ? "Browse every show" : type == .films ? "Browse every film" : "Browse everything")
                }
                .buttonStyle(HousePillStyle(kind: .soft, wide: true))
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
        }
    }

    /// Two to a row; an odd one out takes the whole width.
    private var rows: [[FilmCollection]] {
        let all = FilmCollection.shown(for: type), size = textSize.isAccessibilitySize ? 1 : 2
        return stride(from: 0, to: all.count, by: size).map { Array(all[$0..<min($0 + size, all.count)]) }
    }

    private func link(_ collection: FilmCollection) -> some View {
        let kind = collection.kind(for: type)
        let key = "collection.\(collection.rawValue).\(kind == .tv ? "tv" : "film")"
        return NavigationLink {
            MediaBrowseView(kind: kind, collection: collection)
        } label: {
            CollectionCard(title: collection.title, posters: Array((model.lists[key] ?? []).prefix(3)))
        }
        .buttonStyle(PressablePosterStyle())
        .task(id: key) { await model.load(key, [.discover(kind, collection.params(type: type, region: region))]) }
    }
}

private struct CollectionCard: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let posters: [MediaItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).houseText(.row).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
            Spacer(minLength: 66)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(theme.tint)
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: -14) {
                ForEach(posters) { item in
                    CachedAsyncImage(url: AppConfig.posterURL(path: item.poster_path, size: "w154"))
                        .frame(width: 54, height: 81)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(2.5)
                        .background(theme.tint, in: RoundedRectangle(cornerRadius: 10.5, style: .continuous))
                        .rotationEffect(.degrees(6))
                }
            }
            .offset(x: -10, y: 26)
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
