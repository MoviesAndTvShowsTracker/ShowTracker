import SwiftUI

/// Search before you type: what's on, what's new, and a few ways in.
struct DiscoverView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppPreferences.self) private var preferences
    @Binding var type: LibraryType
    @Binding var viewed: [RecentlyViewed]
    @State private var model = DiscoverModel()

    private var region: String { preferences.resolvedWatchRegion }
    private var shelves: [DiscoverShelf] { DiscoverShelf.shown(for: type) }

    /// Nothing saved, and the first rows couldn't load.
    private var nothingLoaded: Bool {
        [DiscoverShelf.feature, .topTen].allSatisfy { model.failed.contains(key($0)) && model.lists[key($0)] == nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(LibraryType.allCases, id: \.self) { option in
                            HouseChip(option.rawValue, on: option == type) { type = option }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .padding(.vertical, 12)
                if nothingLoaded {
                    ErrorStateView(message: "Check your connection. Anything in your library still opens.") {
                        Task { await refresh() }
                    }
                } else {
                    if model.failed.contains(key(.feature)) {
                        StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.bottom, 10)
                    }
                    if !viewed.isEmpty { RecentlyViewedRow(viewed: $viewed) }
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(shelves, id: \.self) { shelf in
                            DiscoverShelfRow(shelf: shelf, type: type, items: items(shelf), failed: model.failed.contains(key(shelf)))
                                .task(id: key(shelf)) { await model.load(key(shelf), requests(shelf)) }
                        }
                        CollectionsRow(type: type, region: region, model: model)
                    }
                    // Each type is its own list, so a tap never lands on a row from the last one.
                    .id(type)
                }
            }
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollsToTop(on: .search)
        .refreshable { await refresh() }
    }

    private func key(_ shelf: DiscoverShelf) -> String {
        let services = shelf == .services ? preferences.preferredProviderIds.sorted().map(String.init).joined(separator: "-") : ""
        return "discover.\(shelf.rawValue).\(type.rawValue).\(region).\(services)"
    }

    /// In cinemas skips the film already on top.
    private func items(_ shelf: DiscoverShelf) -> [MediaItem]? {
        let list = model.lists[key(shelf)]
        guard shelf == .inCinemas, let top = DiscoverShelf.feature(model.lists[key(.feature)] ?? []) else { return list }
        return list?.filter { $0.key != top.key }
    }

    private func requests(_ shelf: DiscoverShelf) -> [DiscoverRequest] {
        shelf.requests(type: type, region: region, services: preferences.preferredProviderIds)
    }

    private func refresh() async {
        let wanted = shelves.filter { model.lists[key($0)] != nil || model.failed.contains(key($0)) }
        await withTaskGroup(of: Void.self) { group in
            for shelf in wanted {
                let key = key(shelf), requests = requests(shelf)
                group.addTask { await model.load(key, requests, force: true) }
            }
        }
    }
}

/// What you last opened from Search.
private struct RecentlyViewedRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var viewed: [RecentlyViewed]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Recently viewed").houseText(.row).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Clear") {
                    withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) { viewed = [] }
                    RecentlyViewed.save([])
                }
                .houseText(.row)
                .foregroundStyle(theme.fill)
                .frame(minHeight: 44)
                .accessibilityLabel("Clear recently viewed")
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(viewed) { entry in
                        MediaNavLink(id: entry.id, kind: entry.mediaKind) {
                            CachedAsyncImage(url: AppConfig.posterURL(path: entry.poster, size: "w185"), title: entry.title)
                                .frame(width: 56, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .accessibilityLabel(entry.title)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .frame(height: 84)
        }
        .padding(.bottom, 20)
    }
}
