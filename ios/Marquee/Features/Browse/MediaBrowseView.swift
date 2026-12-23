import SwiftUI

/// Every film or show, narrowed down: type, order and genre here, services and decade in a sheet.
struct MediaBrowseView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppPreferences.self) private var preferences
    @State private var query: BrowseQuery
    @State private var model = BrowseModel()
    @State private var filtering = false

    init(kind: MediaKind, collection: FilmCollection? = nil) {
        _query = State(initialValue: BrowseQuery(kind: kind, collection: collection))
    }

    private var filterCount: Int { (query.providerIds.isEmpty ? 0 : 1) + (query.years == nil ? 0 : 1) }
    /// Both kinds, unless the collection only makes sense for one.
    private var kinds: [MediaKind] {
        guard let collection = query.collection else { return [.movie, .tv] }
        return FilmCollection.shown(for: .films).contains(collection) && FilmCollection.shown(for: .shows).contains(collection) ? [.movie, .tv] : []
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(query.collection?.title ?? "Browse").houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let total = model.total {
                        Text(total.formatted()).houseText(.section).foregroundStyle(theme.muted).monospacedDigit().accessibilityLabel("\(total) titles")
                    }
                }
                .padding(.horizontal, 20)
                pills
                content
            }
            .padding(.bottom, 32)
        }
        .background(theme.ground)
        .toolbarTitleDisplayMode(.inline)
        .task(id: query) { await model.load(query) }
        .refreshable { await model.load(query, again: true) }
        .onAppear { query.watchRegion = preferences.resolvedWatchRegion }
        .sheet(isPresented: $filtering) {
            BrowseFiltersSheet(query: query, mine: preferences.preferredProviderIds) { query = $0 }
        }
    }

    private var pills: some View {
        VStack(alignment: .leading, spacing: 8) {
            row {
                Button { filtering = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                        Text(filterCount == 0 ? "Filters" : "Filters, \(filterCount)")
                    }
                    .houseText(.caption)
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(theme.soft, in: Capsule())
                    .overlay { if filterCount > 0 { Capsule().strokeBorder(theme.seat, lineWidth: 2) } }
                }
                .buttonStyle(PressablePosterStyle())
                ForEach(kinds, id: \.self) { kind in
                    HouseChip(kind == .movie ? "Films" : "Shows", on: query.kind == kind) {
                        query.kind = kind
                        // Films and shows don't share every genre.
                        if !BrowseGenre.catalog(for: kind).contains(where: { $0.id == query.genreId }) { query.genreId = nil }
                    }
                }
                if query.collection == nil {
                    Capsule().fill(theme.line).frame(width: 2, height: 22).accessibilityHidden(true)
                    ForEach(BrowseSort.allCases) { sort in
                        HouseChip(sort.label, on: query.sort == sort) { query.sort = sort }
                    }
                }
            }
            if query.collection == nil {
                row {
                    HouseChip("Any genre", on: query.genreId == nil) { query.genreId = nil }
                    ForEach(BrowseGenre.catalog(for: query.kind)) { genre in
                        HouseChip(genre.name, on: query.genreId == genre.id) { query.genreId = genre.id }
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func row(@ViewBuilder _ chips: () -> some View) -> some View {
        ScrollView(.horizontal) { HStack(spacing: 8, content: chips).padding(.horizontal, 20) }.scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var content: some View {
        if !model.items.isEmpty {
            if model.failed { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.bottom, 10) }
            PosterGrid(items: model.items, caption: { $0.year ?? "" }) { Task { await model.loadMore() } }
                // A new choice is a new list, so a tap never lands on the last one's posters.
                .id("\(query)")
            if !query.providerIds.isEmpty {
                Text("Where to watch comes from JustWatch.").houseText(.small).foregroundStyle(theme.muted).padding(.horizontal, 20).padding(.top, 20)
            }
        } else if model.loading {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 18) {
                ForEach(0..<9, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.soft).aspectRatio(2 / 3, contentMode: .fit).padding(.bottom, 40)
                }
            }
            .padding(.horizontal, 20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
            SlowServerLine().padding(.horizontal, 20)
        } else if model.failed {
            ErrorStateView(message: "Check your connection and try again.") { Task { await model.load(query, again: true) } }
        } else {
            EmptyState("Nothing fits all of that.", button: filterCount > 0 || query.genreId != nil ? "Clear filters" : nil) {
                query.providerIds = []
                query.years = nil
                query.genreId = nil
            }
        }
    }
}
