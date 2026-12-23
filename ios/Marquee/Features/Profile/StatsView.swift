import SwiftUI

/// Your hours, a week at a time or all at once.
struct StatsView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var stats: DashboardStats? = UITestingFixtures.emptyDiary ? nil : DiaryService.cachedDashboardStats()
    @State private var range: StatsRangeKey?
    @State private var loading = true
    @State private var failed = false
    @State private var sharing = false

    var body: some View {
        ScrollView {
            if let stats, StatsPage.enough(stats) {
                let key = range ?? StatsPage.opening(stats)
                page(StatsPage(key, stats), key)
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
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if let stats, StatsPage.enough(stats) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Share", systemImage: "square.and.arrow.up") { sharing = true }
                        .disabled(StatsPage(range ?? StatsPage.opening(stats), stats).quiet)
                }
            }
        }
        .sheet(isPresented: $sharing) {
            if let stats { ShareCardSheet(headline: stats.tasteHeadline ?? "Your diary so far", page: StatsPage(range ?? StatsPage.opening(stats), stats)) }
        }
        .task { if stats == nil || Freshness.shared.isStale("stats") { await load() } else { loading = false } }
        .refreshable { await load(refresh: true) }
    }

    private func page(_ page: StatsPage, _ key: StatsRangeKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HouseSegments(selection: Binding { key } set: { range = $0 }, options: StatsRangeKey.allCases.map { ($0, $0.title) })
            if failed { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20).padding(.top, 10) }
            VStack(alignment: .leading, spacing: 0) {
                Text(page.quiet ? "Nothing yet" : StatsPage.time(page.minutes))
                    .houseText(.display)
                    .foregroundStyle(theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(page.since).houseText(.body).foregroundStyle(theme.muted)
            }
            .contentTransition(.numericText())
            .accessibilityElement(children: .combine)
            .padding(.top, 22)
            if !page.quiet, page.bars.count > 1 {
                SeatBars(items: page.bars.map { .init(label: $0.label, spoken: $0.name, value: StatsPage.short($0.mins), amount: $0.mins) }, start: page.tallest)
                    .id(key)
                    .padding(.top, 18)
            }
            ratings(page)
            if !page.genres.isEmpty {
                title("What you watch")
                GenreBars(genres: page.genres)
            }
            if !page.takes.isEmpty {
                title("You against everyone")
                ForEach(page.takes) { take in TakeRow(take: take) }
            }
            if !page.shows.isEmpty {
                title("Most watched")
                shows(page.shows)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 40)
    }

    private func title(_ words: String) -> some View {
        Text(words).houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader).padding(.top, 32).padding(.bottom, 14)
    }

    @ViewBuilder
    private func ratings(_ page: StatsPage) -> some View {
        if let average = page.average {
            title("How you rate").padding(.bottom, -10)
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                SeatRow(rating: (average * 2).rounded() / 2, size: 15)
                Text("\(average.formatted(.number.precision(.fractionLength(1)))) on average, all time").houseText(.caption).foregroundStyle(theme.muted)
            }
            .accessibilityElement(children: .combine)
            SeatBars(items: page.ratings.enumerated().map { index, count in
                let seats = Double(index + 1) / 2
                return .init(label: index % 2 == 1 ? "\((index + 1) / 2)" : " ", spoken: SeatScale.spoken(seats),
                             value: count.formatted(), amount: count)
            }, start: page.ratings.indices.max { page.ratings[$0] < page.ratings[$1] }, height: 92)
            .padding(.top, 8)
        }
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
                        Text(show.tvTitle ?? "").houseText(.caption).foregroundStyle(theme.ink).lineLimit(1)
                        Text("\(plays.formatted()) \(plays == 1 ? "episode" : "episodes")").houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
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
            stats = try await DiaryService.dashboardStats(refresh: refresh)
            failed = false
            Freshness.shared.markLoaded("stats")
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

/// A title where you and everyone else disagree.
private struct TakeRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    let take: StatsHotTake

    var body: some View {
        let mine = take.userRating ?? 0, others = take.communityRating ?? 0
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
        MediaNavLink(id: Int(take.mediaId ?? "") ?? 0, kind: take.kind == "tv" ? .tv : .movie) {
            layout {
                CachedAsyncImage(url: AppConfig.posterURL(path: take.poster), title: take.title ?? "")
                    .frame(width: 44, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(take.title ?? "").houseText(.row).foregroundStyle(theme.ink).lineLimit(2)
                    Text("Everyone: \(others.formatted(.number.precision(.fractionLength(1)))). You: \(mine.formatted())")
                        .houseText(.caption).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
                SeatRow(rating: mine)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(take.title ?? ""). Everyone gives it \(others.formatted(.number.precision(.fractionLength(1)))) out of 5. You gave it \(mine.formatted()).")
        }
    }
}
