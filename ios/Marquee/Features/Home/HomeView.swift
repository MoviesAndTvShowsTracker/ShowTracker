import SwiftUI

struct HomeView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.marqueeTheme) private var theme

    @State private var feed = HomeFeed.empty
    @State private var loading = true
    @State private var error: String?
    @State private var upNext = UpNextModel.live()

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
                    if HomeFeedLogic.isStarter(feed) {
                        StarterSection { Task { HomeService.clearCache(); await load() } }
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
        .navigationDestination(for: HomeRoute.self) { _ in UpNextScreen(model: upNext) }
        .refreshable { await load() }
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
        if !tonight.isEmpty {
            TonightSection(candidates: tonight, isDone: upNext.isDone) { pick in Task { await upNext.log(pick) } }
        }
        UpNextSection(model: upNext, today: today)
        WeekStrip(week: WeekModel(agenda: feed.thisWeek, today: today))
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

    private func load() async {
        error = nil
        if loading, let cached = HomeService.cached() {
            apply(cached)
            loading = false
        }
        do {
            let fresh = try await HomeService.load()
            apply(fresh)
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
        HomeService.clearCache()
        guard let fresh = try? await HomeService.load() else { return }
        apply(fresh)
        HomeService.store(fresh)
        Freshness.shared.markLoaded("home")
        await afterLoad(fresh)
    }

    private func afterLoad(_ feed: HomeFeed) async {
        let next = feed.upNext.first?.track
        let recap = feed.recap
        WidgetSnapshotStore.save(
            continueTitle: next?.tvTitle,
            continueSubtitle: next.map { ShowProgress.from(track: $0).episodeLine },
            continuePoster: next?.posterPath,
            weekFilms: recap?.filmsThisWeek,
            weekEpisodes: recap?.episodesThisWeek,
            weekMins: recap?.totalMinsThisWeek,
            weekStreak: recap?.streak
        )
        let schedule = feed.thisWeek.filter { $0.kind == "airing" }.map {
            ScheduleEpisode(
                tvId: $0.tvId, title: $0.title, posterPath: $0.posterPath,
                season: $0.season, episode: $0.episode, episodeName: $0.episodeName, airDate: $0.airDate
            )
        }
        await EpisodeAlertScheduler.refresh(schedule: schedule, enabled: preferences.episodeAlertsEnabled)
    }
}
