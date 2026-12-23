import SwiftUI

/// Everything you've watched, saved or loved, as a wall of posters.
struct LibraryView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @State private var list: LibraryList
    @State private var look: LibraryLook
    @State private var colours: [String: UInt32] = [:]
    @State private var mixing = false
    @State private var opened: Opened?
    @State private var openRoute: OpenRoute?
    @Namespace private var zoomSpace
    private var store: LibraryStore { .shared }

    init(list: LibraryList? = nil) {
        LibraryStore.shared.loadSaved()
        let first = list ?? LibraryList(rawValue: UserDefaults.standard.string(forKey: "library.list") ?? "") ?? .watching
        _list = State(initialValue: first)
        _look = State(initialValue: LibraryLook.saved(for: first))
    }

    var body: some View {
        let shown = LibraryQuery.run(store.entries, list: list, type: look.type, sort: look.sort, colours: colours)
        let counts = LibraryQuery.counts(store.entries)
        PosterWall(
            items: shown.map { $0.tile(in: list) },
            zoom: $look.zoom,
            list: [list.rawValue, look.type.rawValue, look.sort.rawValue, "\(router.toTop[.library, default: 0])"],
            onOpen: open,
            menu: { menu(for: $0) },
            refresh: { await store.refresh(force: true) }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                header(counts)
                if shown.isEmpty { emptyState }
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { openedPoster }
        .overlay(alignment: .top) { statusVeil }
        .safeAreaInset(edge: .bottom) {
            if !shown.isEmpty { ZoomSlider(zoom: $look.zoom).padding(.bottom, 10) }
        }
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationDestination(item: $openRoute) { route in
            Group {
                switch route.title {
                case .show(let id): TVDetailView(tvId: id)
                case .film(let id): MovieDetailView(movieId: id)
                }
            }
            .navigationTransition(.zoom(sourceID: route.key, in: zoomSpace))
        }
        .onChange(of: look) { look.save(for: list) }
        .onChange(of: openRoute) { if openRoute == nil { opened = nil } }
        .task { await store.refresh() }
        .task(id: look.sort == .colour ? store.entries.count : -1) { await mixColours() }
    }

    // MARK: - Header

    private func header(_ counts: [LibraryList: Int]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Library").houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                sortMenu
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 20) {
                        ForEach(LibraryList.allCases, id: \.self) { item in listButton(item, counts[item, default: 0], reader) }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(list, anchor: .center) }
            }
            .padding(.top, 6)
            if !list.showsOnly {
                HStack(spacing: 8) {
                    ForEach(LibraryType.allCases, id: \.self) { type in typeButton(type) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            if store.error != nil, store.isLoaded {
                StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.top, 10)
            }
        }
        .padding(.bottom, 14)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $look.sort) {
                ForEach(LibrarySort.allCases, id: \.self) { Text($0.rawValue) }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.arrow.down").font(.footnote.weight(.semibold))
                Text(mixing ? "Mixing colours" : look.sort.rawValue).houseText(.caption)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(theme.soft, in: Capsule())
        }
        .accessibilityLabel("Sort by \(look.sort.rawValue)")
    }

    private func listButton(_ item: LibraryList, _ count: Int, _ reader: ScrollViewProxy) -> some View {
        let on = item == list
        return Button {
            guard !on else { return }
            Haptics.tick()
            list = item
            look = LibraryLook.saved(for: item)
            UserDefaults.standard.set(item.rawValue, forKey: "library.list")
            withAnimation(reduceMotion ? nil : MarqueeMotion.settle) { reader.scrollTo(item, anchor: .center) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(item.name).houseText(.section)
                Text(count.formatted()).houseText(.small).monospacedDigit()
            }
            .foregroundStyle(on ? theme.ink : theme.muted)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) {
                Capsule().fill(on ? theme.seat : .clear).frame(height: 3).padding(.bottom, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(item)
        .accessibilityLabel("\(item.name), \(count)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func typeButton(_ type: LibraryType) -> some View {
        let on = type == look.type
        return Button {
            guard !on else { return }
            Haptics.tick()
            look.type = type
        } label: {
            Text(type.rawValue)
                .houseText(.caption)
                .foregroundStyle(on ? theme.ink : theme.muted)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(on ? theme.tint : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var emptyState: some View {
        if !store.isLoaded {
            if let error = store.error {
                ErrorStateView(message: error) { Task { await store.refresh(force: true) } }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(0..<12, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.soft).aspectRatio(2 / 3, contentMode: .fit)
                    }
                }
                .padding(.horizontal, PosterWall<EmptyView>.margin)
                .accessibilityElement()
                .accessibilityLabel("Loading")
                SlowServerLine().padding(20)
            }
        } else if look.type != .all, !list.showsOnly {
            EmptyState("No \(look.type == .films ? "films" : "shows") here yet.")
        } else {
            switch list {
            case .watching: EmptyState("Nothing on the go.", button: "Find a show") { router.open(.search) }
            case .watchlist: EmptyState("Save something for a rainy night.", button: "Search") { router.open(.search) }
            case .watched: EmptyState("Your first one goes here.", button: "Search") { router.open(.search) }
            case .favourites: EmptyState("Tap the heart on anything you love.")
            case .paused: EmptyState("Nothing on hold.")
            }
        }
    }

    /// Keeps the clock readable while posters pass under it.
    private var statusVeil: some View {
        Color.clear.frame(height: 0)
            .background { theme.ground.opacity(0.9).ignoresSafeArea(edges: .top) }
            .allowsHitTesting(false)
    }

    // MARK: - Opening a title

    private struct Opened { let key: String; let url: URL?; let title: String; let frame: CGRect; let radius: CGFloat }
    private struct OpenRoute: Hashable { let key: String; let title: TitleRoute }

    /// The page grows out of the poster you tapped, so a copy of it stands in the same spot.
    @ViewBuilder
    private var openedPoster: some View {
        if let opened {
            GeometryReader { geo in
                let origin = geo.frame(in: .global).origin
                CachedAsyncImage(url: opened.url, title: opened.title)
                    .clipShape(RoundedRectangle(cornerRadius: opened.radius, style: .continuous))
                    .matchedTransitionSource(id: opened.key, in: zoomSpace)
                    .frame(width: opened.frame.width, height: opened.frame.height)
                    .offset(x: opened.frame.minX - origin.x, y: opened.frame.minY - origin.y)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func open(_ item: WallItem, _ tile: UIView) {
        guard let entry = store.entries.first(where: { $0.key == item.id }), let id = Int(entry.id) else { return }
        opened = Opened(
            key: entry.key, url: AppConfig.posterURL(path: entry.posterPath), title: entry.title,
            frame: tile.convert(tile.bounds, to: nil), radius: tile.layer.cornerRadius
        )
        // The stand-in has to be on screen before the page can grow from it.
        Task { openRoute = OpenRoute(key: entry.key, title: entry.kind == .tv ? .show(id) : .film(id)) }
    }

    // MARK: - Long press

    private func menu(for item: WallItem) -> UIMenu? {
        guard let entry = store.entries.first(where: { $0.key == item.id }) else { return nil }
        let loved = entry.lists.contains(.favourites), queued = entry.lists.contains(.watchlist)
        return UIMenu(title: entry.title, children: [
            UIAction(title: loved ? "Remove from favourites" : "Add to favourites", image: UIImage(systemName: loved ? "heart.slash" : "heart")) { _ in
                change { try await entry.setFavourite(!loved) }
            },
            UIAction(title: queued ? "Remove from watchlist" : "Add to watchlist", image: UIImage(systemName: queued ? "bookmark.slash" : "bookmark")) { _ in
                change { try await entry.setWatchlist(!queued) }
            },
        ])
    }

    private func change(_ work: @escaping @MainActor () async throws -> Void) {
        Haptics.seat()
        Task {
            do { try await work() } catch { Feedback.failed("Couldn’t save that. Try again.") }
        }
    }

    private func mixColours() async {
        guard look.sort == .colour else { return }
        mixing = true
        defer { mixing = false }
        let found = await PosterColourStore.shared.colours(for: store.entries.compactMap(\.posterPath))
        if !Task.isCancelled { colours = found }
    }
}

/// Size, type and sort, remembered for each list.
struct LibraryLook: Codable, Equatable {
    var type = LibraryType.all
    var sort = LibrarySort.recent
    var zoom = WallZoom.three

    static func saved(for list: LibraryList) -> LibraryLook {
        UserDefaults.standard.data(forKey: "library.look.\(list.rawValue)").flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? LibraryLook()
    }

    func save(for list: LibraryList) {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "library.look.\(list.rawValue)")
    }
}

private extension LibraryEntry {
    func tile(in list: LibraryList) -> WallItem {
        let share: Double? = list.showsOnly && (aired ?? 0) > 0 ? min(1, Double(watched ?? 0) / Double(aired!)) : nil
        let seen = share == nil ? nil : "\(watched ?? 0) of \(aired ?? 0) episodes watched"
        let stars = rating.map { SeatScale.spoken(Double($0) / 2) }
        return WallItem(id: key, title: title, posterPath: posterPath, progress: share,
                        spoken: [title, year.map(String.init), seen, stars].compactMap { $0 }.joined(separator: ", "))
    }

    func setFavourite(_ on: Bool) async throws {
        switch (kind, on) {
        case (.movie, true): try await DiaryService.addMovieFavorite(movieBody)
        case (.movie, false): try await DiaryService.removeMovieFavorite(id: id)
        case (.tv, true): try await DiaryService.addTVFavorite(showBody)
        case (.tv, false): try await DiaryService.removeTVFavorite(id: id)
        }
    }

    func setWatchlist(_ on: Bool) async throws {
        switch (kind, on) {
        case (.movie, true): try await DiaryService.addMovieWatchlist(movieBody)
        case (.movie, false): try await DiaryService.removeMovieWatchlist(id: id)
        case (.tv, true): try await DiaryService.addTVWatchlist(showBody)
        case (.tv, false): try await DiaryService.removeTVWatchlist(id: id)
        }
        HomeService.clearCache()
    }

    var movieBody: MovieIdBody { MovieIdBody(movieId: id, movieTitle: title, moviePosterImage: posterPath, movieRuntime: nil) }
    var showBody: TVIdBody { TVIdBody(tvId: id, tvTitle: title, tvPosterImage: posterPath) }
}
