import SwiftUI

/// Your nights as seats, then what they say about you.
struct StatsView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var phase
    @State private var stats: DashboardStats? = UITestingFixtures.emptyDiary ? nil : DiaryService.cachedDashboardStats()
    @State private var range: StatsRangeKey?
    @State private var loading = true
    @State private var failed = false
    @State private var sharing = false
    /// The velvet has scrolled away, so the bar goes back to the page's colours.
    @State private var pastHero = false

    var body: some View {
        let ready = stats.flatMap { StatsPage.enough($0) ? $0 : nil }
        ScrollView {
            if let ready {
                let key = range ?? StatsPage.opening(ready)
                content(ready, StatsPage(key, ready), key)
            } else if stats == nil, loading {
                waiting
            } else if stats == nil, failed {
                ErrorStateView(message: "Check your connection and try again.") { Task { await load() } }
            } else {
                EmptyState("Log three things and this fills up.").padding(.top, 12)
            }
        }
        .background(theme.ground)
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        // A coloured bar is what turns the clock white too.
        .toolbarBackground(ready != nil && !pastHero ? MarqueeTheme.velvet.ground : theme.ground, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        .toolbarColorScheme(ready != nil && !pastHero ? .dark : scheme, for: .navigationBar)
        .toolbar {
            if ready != nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Share", systemImage: "square.and.arrow.up") { sharing = true } }
            }
        }
        .sheet(isPresented: $sharing) {
            if let stats { ShareCardSheet(headline: stats.tasteHeadline ?? "Your diary so far", page: shared(stats)) }
        }
        .task { if stats == nil || Freshness.shared.isStale("stats") { await load() } else { loading = false } }
        // Left open overnight, it comes back to today.
        .onChange(of: phase) { if phase == .active, Freshness.shared.isStale("stats") { Task { await load() } } }
        .refreshable { await load(refresh: true) }
    }

    /// What you're looking at, or everything when that has nothing in it.
    private func shared(_ stats: DashboardStats) -> StatsPage {
        let page = StatsPage(range ?? StatsPage.opening(stats), stats)
        return page.quiet ? StatsPage(.all, stats) : page
    }

    private func content(_ stats: DashboardStats, _ page: StatsPage, _ key: StatsRangeKey) -> some View {
        let entries = LibraryStore.shared.entries, taste = TasteYears(stats.house?.genres)
        return VStack(alignment: .leading, spacing: 0) {
            StatsHero(page: page, house: HouseNights(stats.house), range: Binding { key } set: { range = $0 }, failed: failed)
                // Pulling down shows more velvet, not a white gap.
                .background(alignment: .bottom) { MarqueeTheme.velvet.ground.frame(height: 2000) }
                .environment(\.marqueeTheme, .velvet)
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 0 } action: { pastHero = $0 }
            if !page.shows.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    title("Most watched")
                    shows(page.shows)
                }
                .padding(.horizontal, 20)
                .padding(.top, 32)
            }
            if let race = YearRace(stats.house) { YearRaceView(race: race) }
            if let room = TheRoom(entries, everyone: stats.house?.everyone) { TheRoomView(room: room) }
            if let taste {
                TasteStream(taste: taste)
            } else if !page.genres.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    title("What you watch")
                    GenreBars(genres: page.genres)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 32)
            }
            if let out = WalkOuts(entries) { WalkOutsView(out: out) }
            if let all = BackToBack(minutes: stats.overview?.totalMins ?? 0) { last(all) }
        }
    }

    private func last(_ all: BackToBack) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(all.big).houseText(.display).foregroundStyle(MarqueeTheme.velvet.ink).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
            Text(all.line).houseText(.body).foregroundStyle(MarqueeTheme.velvet.muted).fixedSize(horizontal: false, vertical: true)
            Button("Share your stats") { sharing = true }.buttonStyle(HousePillStyle(wide: true)).padding(.top, 14)
        }
        .padding(.horizontal, 20)
        .padding(.top, 36)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The velvet runs on under the tab bar and past the end.
        .background(alignment: .top) { MarqueeTheme.velvet.ground.frame(height: 2000) }
        .environment(\.marqueeTheme, .velvet)
    }

    private func title(_ words: String) -> some View {
        Text(words).houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
    }

    private func shows(_ shows: [StatsTopShow]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: textSize.isAccessibilitySize ? 2 : 3)
        return LazyVGrid(columns: columns, spacing: 18) {
            ForEach(shows) { show in
                let plays = show.plays ?? 0
                MediaNavLink(id: Int(show.tvId?.stringValue ?? "") ?? 0, kind: .tv) {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear
                            .aspectRatio(2 / 3, contentMode: .fit)
                            .overlay { CachedAsyncImage(url: AppConfig.posterURL(path: show.tvPosterImage), title: show.tvTitle ?? "") }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding(.bottom, 6)
                        Text(show.tvTitle ?? "").houseText(.caption).foregroundStyle(theme.ink).lineLimit(textSize.isAccessibilitySize ? 4 : 1)
                        Text("\(plays.formatted()) \(plays == 1 ? "episode" : "episodes")").houseText(.small).foregroundStyle(theme.muted).lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 16) {
            SkeletonBlock(height: 46, radius: 23)
            SkeletonBlock(height: 46, width: 220)
            SkeletonBlock(height: 150, radius: 18)
            SkeletonBlock(height: 120, radius: 18)
            SlowServerLine()
        }
        .padding(20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private func load(refresh: Bool = false) async {
        defer { loading = false }
        if UITestingFixtures.emptyDiary { return }
        do {
            let fresh = try await DiaryService.dashboardStats(refresh: refresh)
            stats = fresh
            failed = false
            if fresh.isToday() { Freshness.shared.markLoaded("stats") }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}
