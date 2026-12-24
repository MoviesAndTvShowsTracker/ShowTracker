import SwiftUI

/// Day one, over the tabs: what you're in the middle of, then how far in.
struct StarterFlow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: StarterModel

    var body: some View {
        ZStack {
            theme.ground.ignoresSafeArea()
            switch model.step {
            case .picks: StarterPicksView(model: model).transition(move(.leading))
            case .position(let n):
                if model.picks.indices.contains(n) {
                    StarterPositionView(model: model, show: model.picks[n], place: n).id(n).transition(move(.trailing))
                }
            }
        }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.glide, value: model.step)
    }

    private func move(_ edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: edge))
    }
}

struct StarterPicksView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: StarterModel
    @State private var popular: [MediaItem] = []
    /// Found by searching, so they lead the grid.
    @State private var found: [MediaItem] = []
    @State private var failed = false
    @State private var importing = false
    @State private var search = SearchModel()

    private static let request = DiscoverRequest.discover(.tv, [
        "sort_by": "popularity.desc", "vote_count.gte": "1000", "without_genres": "10763,10764,10767", "with_original_language": "en|ko|ja|es|fr|de",
    ])

    private var searching: Bool { !search.words.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What are you in the middle of?")
                        .houseText(.title)
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Pick a few and Home is ready.").houseText(.body).foregroundStyle(theme.muted)
                }
                HouseField(prompt: "Find a show", text: $search.query)
                if !searching {
                    Button { importing = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Coming from another app?").houseText(.row).foregroundStyle(theme.ink)
                                Text("Bring your history from Letterboxd, Trakt, Simkl, IMDb or TV Time").houseText(.caption).foregroundStyle(theme.muted)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).foregroundStyle(theme.muted).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(theme.tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(PressablePosterStyle())
                }
                grid
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .fullScreenCover(isPresented: $importing) { ImportView() }
        .task { await load() }
        .task(id: search.query) { await search.search() }
    }

    @ViewBuilder
    private var grid: some View {
        let shows = searching ? search.results.filter { $0.kind == .tv && $0.poster_path != nil } : found + popular
        if searching, search.failed || (shows.isEmpty && !search.searching && search.answered == search.words) {
            Text(search.failed ? "Couldn't search. Check your connection." : "No show called \u{201C}\(search.words)\u{201D}.")
                .houseText(.body).foregroundStyle(theme.muted).padding(.vertical, 20)
        } else if failed, !searching {
            ErrorStateView(message: "Couldn't load any shows.") { Task { await load() } }.padding(.horizontal, -20)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 10) {
                if shows.isEmpty {
                    ForEach(0..<12, id: \.self) { _ in RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.soft).aspectRatio(2 / 3, contentMode: .fit) }
                }
                ForEach(shows) { show in
                    StarterTile(show: show, picked: model.picks.contains { $0.id == show.id }) { pick(show) }
                }
            }
            .animation(reduceMotion ? nil : MarqueeMotion.settle, value: found)
        }
    }

    private var footer: some View {
        let count = model.picks.count
        return Button(count == 0 ? "Skip for now" : "Continue with \(count) \(count == 1 ? "show" : "shows")") {
            Haptics.tick()
            if count == 0 { model.skip() } else { model.next() }
        }
        .buttonStyle(HousePillStyle(kind: count == 0 ? .soft : .fill, wide: true))
        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(count)))
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: count)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(theme.ground)
    }

    private func pick(_ show: MediaItem) {
        let adding = !model.picks.contains { $0.id == show.id }
        model.toggle(show)
        if adding { Haptics.seat() } else { Haptics.tick() }
        guard searching else { return }
        if adding, !popular.contains(where: { $0.id == show.id }), !found.contains(where: { $0.id == show.id }) { found.insert(show, at: 0) }
        // Straight back to the grid, with the new one lit.
        if adding { search.query = "" }
    }

    private func load() async {
        failed = false
        if UITestingFixtures.isEnabled {
            popular = UITestingFixtures.starterShows
        } else if popular.isEmpty {
            do { popular = Array(try await TMDBService.titles(Self.request).results.filter { $0.poster_path != nil }.prefix(12)) } catch { failed = !Task.isCancelled }
        }
        // Picks from last time that aren't in today's twelve.
        let known = Set(popular.map(\.id))
        found = model.picks.filter { !known.contains($0.id) }
    }
}

/// A poster with a seat on it. Tap to take the seat.
private struct StarterTile: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let show: MediaItem
    let picked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay { CachedAsyncImage(url: AppConfig.posterURL(path: show.poster_path), title: show.displayTitle) }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    if picked { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.seat, lineWidth: 4) }
                }
                .overlay(alignment: .topTrailing) {
                    SeatView(fill: picked ? 1 : 0)
                        .frame(width: 20)
                        .padding(9)
                        .background(theme.ground, in: Circle())
                        .scaleEffect(picked && !reduceMotion ? 1.12 : 1)
                        .padding(7)
                }
                .contentShape(Rectangle())
                .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.seat, value: picked)
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityLabel(show.displayTitle)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}
