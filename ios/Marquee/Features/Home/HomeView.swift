import SwiftUI

struct HomeView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.marqueeTheme) private var theme

    @State private var feed = HomeFeed.empty
    @State private var loading = true
    @State private var error: String?
    @State private var asked = 0
    @State private var upNext = UpNextModel.live()
    @AppStorage(TogetherMode.key) private var choosingBoth = false
    @Environment(AppRouter.self) private var router
    private let pair = PairStore.shared
    private let starter = StarterModel.shared
    private let importer = ImportModel.shared

    var body: some View {
        let today = Date()
        let state = ScreenState.resolve(hasData: !HomeFeedLogic.isStarter(feed), loading: loading, waited: 0, error: error)
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(spacing: 10) {
                    HouseMark(size: 30).accessibilityHidden(true)
                    Text("Marquee").houseText(.section).foregroundStyle(theme.ink)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, -14)

                switch state {
                case .waiting: placeholder
                case .failed(let message): ErrorStateView(message: message) { Task { await load() } }
                case .ready, .stale:
                    if case .stale(let line) = state { StaleLine(text: line).padding(.bottom, -14) }
                    if let message = upNext.errorMessage {
                        InlineErrorBanner(message: message, retry: nil)
                            .task(id: message) {
                                try? await Task.sleep(for: .seconds(5))
                                upNext.errorMessage = nil
                            }
                    }
                    if importer.state != .idle { ImportCard() }
                    if !starter.failed.isEmpty, starter.saving == nil {
                        let lost = starter.failed.count
                        InlineErrorBanner(message: "Couldn't save \(lost == 1 ? "one of your shows" : "\(lost) of your shows").") {
                            starter.retry()
                            Task { await load() }
                        }
                    }
                    if HomeFeedLogic.isStarter(feed), importer.isRunning {
                        EmptyState("Your shows are on their way.")
                    } else if HomeFeedLogic.isStarter(feed) {
                        EmptyState("Nothing on yet. Pick what you're watching and it waits for you here.", button: "Pick your shows") { starter.open() }
                    } else {
                        sections(today)
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollsToTop(on: .home)
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .undoBar(upNext)
        // Up next has its own, so only the screen in front asks.
        .asksWho(upNext, when: router.paths[.home]?.isEmpty ?? true)
        .navigationDestination(for: HomeRoute.self) { _ in UpNextScreen(model: upNext) }
        .refreshable {
            async let them: Void = pair.refresh()
            await load()
            await them
        }
        .task(id: importer.isRunning) {
            await importer.resume()
            await importer.follow()
        }
        // They logged something for you both, so your shows have moved on too.
        .onChange(of: pair.pair.news.map(\.id)) { old, new in
            if !loading, !Set(new).isSubset(of: old) { Task { await reloadAfterMark() } }
        }
        .onChange(of: importer.state) { _, now in
            if case .done = now { Task { await load() } }
        }
        .onChange(of: starter.isOpen) { _, open in
            guard !open, let picked = HomeService.cached() else { return }
            apply(picked)
            Task { await load() }
        }
        .task {
            upNext.onChange = { Task { await reloadAfterMark() } }
            if UITestingFixtures.emptyDiary { loading = false; return }
            if UITestingFixtures.isEnabled {
                feed.upNext = UITestingFixtures.continueItems.map { UpNextItem(track: $0, nextRuntime: 50) }
                feed.recent = UITestingFixtures.diaryItems
                feed.thisWeek = UITestingFixtures.weekAhead(from: Date())
                upNext.replace(feed.upNext, films: [])
                loading = false
                return
            }
            // Tab switches reuse what's on screen unless it's older than a minute or something changed.
            // A fresh view instance has nothing on screen yet, so it always loads.
            guard loading || Freshness.shared.isStale("home") else { return }
            await load()
        }
    }

    @ViewBuilder
    private func sections(_ today: Date) -> some View {
        let tonight = TonightPicker.candidates(feed: HomeFeed(upNext: upNext.items, films: upNext.films), today: today)
        let both = pair.isOn && choosingBoth, offered = both ? TonightPicker.together(tonight, pair) : tonight
        if !pair.pair.firstNews.isEmpty {
            TogetherNewsCard(news: pair.pair.firstNews, name: pair.name) { await reloadAfterMark() }
        }
        if !tonight.isEmpty || pair.isOn {
            TonightSection(candidates: offered, name: pair.isOn ? pair.name : nil, together: pair.isOn ? $choosingBoth : .constant(false), isDone: upNext.isDone) { pick in
                Task { await upNext.log(pick, together: both) }
            }
        }
        if both {
            SharedShows(shows: pair.shared.filter { show in !offered.contains { $0.id == "tv-\(show.tvId)" } }, items: upNext.items, name: pair.name)
        } else {
            UpNextSection(model: upNext, today: today)
            WeekStrip(week: WeekModel(agenda: feed.thisWeek, today: today))
        }
    }

    /// Still shapes where the dial, the pick and the rows will be.
    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 16) {
            SkeletonBlock(height: 32, width: 250)
            SkeletonBlock(height: 46, radius: 23)
            SkeletonBlock(height: 300, radius: 26)
            ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 58, radius: 13) }
            SlowServerLine()
        }
        .padding(.horizontal, 20)
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }

    private func apply(_ next: HomeFeed) {
        feed = next
        upNext.replace(next.upNext, films: next.films)
        let tracks = next.upNext.prefix(24).map(\.track)
        Task { await EpisodeMarker.prefetch(Array(tracks)) }
    }

    /// Nil when a newer request has overtaken this one: its answer is from before the last change.
    private func ask() async throws -> HomeFeed? {
        asked += 1
        let mine = asked
        let fresh = try await HomeService.load()
        return mine == asked ? fresh : nil
    }

    private func load() async {
        error = nil
        if loading, let cached = HomeService.cached() {
            apply(cached)
            loading = false
        }
        do {
            // Day one's picks go in first, or Home would come back without them.
            if let saving = starter.saving { _ = await saving.value }
            guard let fresh = try await ask() else { loading = false; return }
            apply(fresh)
            starter.offer(for: fresh)
            HomeService.store(fresh)
            Freshness.shared.markLoaded("home")
            loading = false
            await afterLoad(fresh)
        } catch {
            self.error = error.localizedDescription
            loading = false
        }
    }

    /// After a mark or undo: refresh air dates, recap and recent without a skeleton.
    private func reloadAfterMark() async {
        if pair.isOn { Task { await pair.refresh() } }
        if await Outbox.shared.waiting > 0 {
            // No signal: what's on screen is the newest there is.
            feed.upNext = upNext.items
            feed.films = upNext.films
            HomeService.store(feed)
            LibraryStore.shared.keep()
            await HomeSurfaces.updateWidgets(feed)
            return
        }
        HomeService.clearCache()
        guard let fresh = try? await ask() else { return }
        apply(fresh)
        HomeService.store(fresh)
        Freshness.shared.markLoaded("home")
        await afterLoad(fresh)
    }

    private func afterLoad(_ feed: HomeFeed) async {
        await HomeSurfaces.update(feed, alerts: preferences.episodeAlertsEnabled)
    }
}
