import SwiftUI

/// You: how you watch, what you love, and the way to the rest.
struct ProfileView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var phase
    @State private var importing = false
    @State private var sharing: SharePicture?
    @State private var stats: DashboardStats? = UITestingFixtures.emptyDiary ? nil : DiaryService.cachedDashboardStats()
    @State private var colours: [String: UInt32] = [:]
    @State private var loading = true
    @State private var failed = false
    @State private var showStats = UITestingFixtures.startTab == "stats"
    @State private var showBadges = UITestingFixtures.startTab == "badges"

    /// The stage has scrolled away, so the clock sits on the page's own colour.
    @State private var pastStage = false

    private var entries: [LibraryEntry] { UITestingFixtures.emptyDiary ? [] : LibraryStore.shared.entries }

    /// A diary that couldn't be fetched isn't an empty one.
    private var reallyEmpty: Bool { entries.isEmpty && (LibraryStore.shared.isLoaded || UITestingFixtures.emptyDiary) }

    /// Nothing to show yet: still loading, or it failed.
    private var bare: Bool { entries.isEmpty && stats == nil && (loading || failed) }

    var body: some View {
        let model = ProfileModel(stats: stats, entries: entries, colours: colours), stage = MarqueeTheme.stage(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if bare {
                    VStack(alignment: .leading, spacing: 0) {
                        top(model)
                        if loading { waiting } else {
                            ErrorStateView(message: "Check your connection and try again.") { Task { await load() } }.padding(.horizontal, -20)
                        }
                    }
                    .padding(.horizontal, 20)
                } else {
                    stageSection(model)
                        // Pulling down shows more stage, not a white gap.
                        .background(alignment: .bottom) { stage.ground.frame(height: 2000) }
                        .environment(\.marqueeTheme, stage)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 0 } action: { pastStage = $0 }
                    page(model)
                }
            }
            .padding(.bottom, 40)
        }
        .overlay(alignment: .top) {
            // Keeps the clock readable over whatever scrolls under it.
            Color.clear.frame(height: 0)
                .background(pastStage || bare ? theme.ground : stage.ground, ignoresSafeAreaEdges: .top)
                .animation(MarqueeMotion.reduced, value: pastStage)
        }
        .scrollsToTop(on: .you)
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showStats) { StatsView() }
        .onChange(of: AppRouter.shared.stats, initial: true) {
            guard AppRouter.shared.stats else { return }
            AppRouter.shared.stats = false
            showStats = true
        }
        .navigationDestination(isPresented: $showBadges) { BadgesView(stats: stats) }
        .task { if stats == nil || Freshness.shared.isStale("you") { await load() } else { loading = false } }
        .task(id: entries.count) { await mixColours() }
        // Left open overnight, it comes back to today.
        .onChange(of: phase) { if phase == .active, Freshness.shared.isStale("you") { Task { await load() } } }
        .refreshable { await load() }
        .sheet(item: $sharing) { ShareSheet(picture: $0) }
    }

    /// Who you are, how you watch, and what you love.
    private func stageSection(_ model: ProfileModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                top(model)
                Text(model.headline)
                    .houseText(.title)
                    .foregroundStyle(MarqueeTheme.stage(scheme).ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 18)
                if let detail = reallyEmpty ? "Log a film or an episode and this page fills up." : model.detail {
                    Text(detail).houseText(.body).foregroundStyle(MarqueeTheme.stage(scheme).muted).padding(.top, 4)
                }
                if failed { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20).padding(.top, 10) }
            }
            .padding(.horizontal, 20)
            if model.hand.isEmpty {
                Color.clear.frame(height: 28)
            } else {
                FavouriteStage(hand: model.hand, newest: model.newest)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func top(_ model: ProfileModel) -> some View {
        HStack(spacing: 12) {
            NavigationLink { EditProfileView() } label: { NameLabel(since: model.since) }.buttonStyle(PressableRowStyle())
            Spacer(minLength: 0)
            if !model.hand.isEmpty {
                Button { sharing = .favourites(entries) } label: { RoundMark(symbol: "square.and.arrow.up") }
                    .buttonStyle(PressablePosterStyle())
                    .accessibilityLabel("Share your favourites")
            }
            NavigationLink { SettingsView() } label: { RoundMark(symbol: "gearshape.fill") }
                .buttonStyle(PressablePosterStyle())
                .accessibilityLabel("Settings")
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func page(_ model: ProfileModel) -> some View {
        if reallyEmpty {
            VStack(spacing: 10) {
                Button("Find something to watch") { AppRouter.shared.open(.search) }
                    .buttonStyle(HousePillStyle(wide: true))
                Button("Coming from another app?") { importing = true }
                    .buttonStyle(HousePillStyle(kind: .soft, wide: true))
                    .fullScreenCover(isPresented: $importing) { ImportView() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
        }
        let then = OtherYears.items(stats?.house?.then)
        if !then.isEmpty { OtherYearsView(items: then) }
        let later = WatchlistEnd.films(in: entries)
        if later.count >= 3 { WatchlistEndView(films: later).environment(\.marqueeTheme, .velvet) }
        VStack(alignment: .leading, spacing: 32) {
            if PairStore.shared.isKnown { WatchingWithRow() }
            if let door = model.door {
                NavigationLink { StatsView() } label: { StatsDoor(title: door, house: HouseNights(stats?.house)) }
                    .buttonStyle(PressableRowStyle())
                    .accessibilityIdentifier("stats-door")
            }
            badges
            if !entries.isEmpty { links }
        }
        .padding(.horizontal, 20)
        .padding(.top, 32)
    }

    private var badges: some View {
        let all = BadgeCatalog.badges(from: stats), next = BadgeCatalog.next(all), earned = all.filter(\.earned)
        // The last few you earned, then the one you're filling.
        let row = Array((earned.suffix(next == nil ? 4 : 3) + [next].compactMap { $0 } + all.filter { !$0.earned && $0.id != next?.id }).prefix(textSize.isAccessibilitySize ? 3 : 4))
        return NavigationLink { BadgesView(stats: stats) } label: {
            VStack(alignment: .leading, spacing: 0) {
                DoorTitle(next?.away ?? (earned.count == all.count ? "Every badge earned" : "Your first badge is one log away"))
                Text(next.map { "\($0.title). \($0.soFar)" } ?? "\(earned.count) of \(all.count) earned")
                    .houseText(.body).foregroundStyle(theme.muted).padding(.top, 4)
                HStack(spacing: 0) {
                    ForEach(row) { BadgeSeat(value: $0.mark, progress: $0.progress).frame(maxWidth: .infinity) }
                }
                .padding(.top, 18)
            }
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableRowStyle())
        .accessibilityHint("Opens your badges")
    }

    private var links: some View {
        VStack(spacing: 0) {
            theme.line.frame(height: 1)
            PageRow(title: "Notes", detail: "Everything you've written") {
                AppRouter.shared.diaryNotes = true
                AppRouter.shared.open(.diary)
            }
            let watched = LibraryQuery.counts(entries)[.watched, default: 0]
            PageRow(title: "Everything you've watched", detail: "\(watched.formatted()) \(watched == 1 ? "title" : "films and shows")") {
                AppRouter.shared.open(.library(.watched))
            }
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 14) {
            SkeletonBlock(height: 34, width: 260)
            SkeletonBlock(height: 18, width: 200)
            SkeletonBlock(height: 210, radius: 26)
            SkeletonBlock(height: 150, radius: 28)
            SlowServerLine()
        }
        .padding(.top, 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private func load() async {
        defer { loading = false }
        if UITestingFixtures.emptyDiary { return }
        async let library: Void = LibraryStore.shared.refresh()
        do {
            let fresh = try await DiaryService.dashboardStats()
            stats = fresh
            failed = false
            if fresh.isToday() { Freshness.shared.markLoaded("you") }
        } catch {
            if !Task.isCancelled { failed = true }
        }
        await library
    }

    private func mixColours() async {
        let wanted = ProfileModel.coloured(entries).compactMap(\.posterPath)
        guard !wanted.isEmpty else { return }
        let found = await PosterColourStore.shared.colours(for: wanted)
        if !Task.isCancelled { withAnimation(MarqueeMotion.reduced) { colours = found } }
    }
}

/// A heading that leads somewhere.
struct DoorTitle: View {
    @Environment(\.marqueeTheme) private var theme
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(words).houseText(.heading).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.body.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
    }
}

/// This year's seats, small. The way into Stats.
private struct StatsDoor: View {
    let title: String
    let house: HouseNights?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DoorTitle(title)
            if let house { SeatHouse(house: house, range: .year, order: .calendar, touched: .constant(nil), velvet: false).frame(height: 196).padding(.horizontal, -6) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Opens your stats")
    }
}

private struct RoundMark: View {
    @Environment(\.marqueeTheme) private var theme
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(theme.ink)
            .frame(width: 44, height: 44)
            .background(theme.soft, in: Circle())
    }
}

/// Your photo and name, and how long you've been at it. Tap to change them.
private struct NameLabel: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(AuthStore.self) private var auth
    @State private var photo: UIImage?
    let since: Int?

    var body: some View {
        let name = ProfileModel.name(auth.profile, auth.session)
        HStack(spacing: 12) {
            Avatar(photo: photo, name: name ?? "", size: 52)
            VStack(alignment: .leading, spacing: 0) {
                Text(name ?? "Add your name").houseText(.section).foregroundStyle(theme.ink)
                if let since { Text("Watching since \(String(since))").houseText(.caption).foregroundStyle(theme.muted) }
            }
            .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Change your name or photo")
        .onAppear { photo = ProfileAvatarStore.load() }
    }
}

/// Your photo, or your initial on a seat.
struct Avatar: View {
    @Environment(\.marqueeTheme) private var theme
    let photo: UIImage?
    let name: String
    let size: CGFloat

    var body: some View {
        Group {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Text(name.isEmpty ? "Y" : name.prefix(1).uppercased())
                    .font(.custom("Figtree-ExtraBold", fixedSize: size * 0.46))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.seat)
            }
        }
        .frame(width: size, height: size)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: size * 0.42, bottomLeadingRadius: size * 0.34, bottomTrailingRadius: size * 0.34, topTrailingRadius: size * 0.42, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// A title, a line about it, and where it goes.
struct PageRow<Destination: View>: View {
    let title: String
    let detail: String
    private let destination: (() -> Destination)?
    private let action: () -> Void

    init(title: String, detail: String, @ViewBuilder destination: @escaping () -> Destination) {
        (self.title, self.detail, self.destination, action) = (title, detail, destination, {})
    }

    var body: some View {
        if let destination {
            NavigationLink(destination: destination) { PageRowLabel(title: title, detail: detail) }.buttonStyle(PressableRowStyle())
        } else {
            Button(action: action) { PageRowLabel(title: title, detail: detail) }.buttonStyle(PressableRowStyle())
        }
    }
}

extension PageRow where Destination == EmptyView {
    init(title: String, detail: String, action: @escaping () -> Void) {
        (self.title, self.detail, destination, self.action) = (title, detail, nil, action)
    }
}

private struct PageRowLabel: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).houseText(.row).foregroundStyle(theme.ink)
                Text(detail).houseText(.caption).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
