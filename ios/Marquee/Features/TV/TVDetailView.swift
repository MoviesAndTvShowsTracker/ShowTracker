import SwiftUI

/// A show: slide through its seasons, tap what you've watched.
struct TVDetailView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tvId: Int

    @State private var model: ShowModel
    @State private var fold = HeaderFold()
    /// Nil until we know whether you've started it.
    @State private var chosenPane: ShowPane?
    @State private var headerHeight: CGFloat = 0
    @State private var barHeight: CGFloat = 0
    @State private var confirming: ShowAction?

    init(tvId: Int) {
        self.tvId = tvId
        _model = State(initialValue: ShowModel(tvId: tvId))
    }

    private var entry: LibraryEntry? { LibraryStore.shared.entry(LibraryEntry.key(.tv, String(tvId))) }
    private let pair = PairStore.shared
    private var name: String { model.detail?.displayTitle ?? entry?.title ?? " " }
    private var link: URL { URL(string: "https://www.themoviedb.org/tv/\(tvId)")! }

    private var state: TVHeaderState {
        TVShowPageLogic.headerState(
            status: model.log.tracking?.status, showRating: model.log.rating, seasons: model.seasons.map(\.number),
            firstAirDate: model.detail?.first_air_date, showStatus: model.detail?.status, today: .now
        )
    }

    /// Started shows open on their episodes, new ones on what they're about.
    private var pane: ShowPane { chosenPane ?? (model.log.tracking == nil ? .about : .episodes) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("top")
            }
            .contentMargins(.top, max(0, headerHeight - barHeight), for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectHidden(true, for: .top)
            .refreshable { await model.load() }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in fold.scrolled(to: y) }
            .onChange(of: model.season) { place(proxy) }
            .onChange(of: model.episodes[model.season] != nil) { place(proxy) }
            .onChange(of: pane) { place(proxy) }
        }
        .overlay(alignment: .top) { header.ignoresSafeArea(edges: .top) }
        .background(theme.ground.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { FoldedTitle(title: name, fold: fold) }
            ToolbarItem(placement: .topBarTrailing) {
                Button("More", systemImage: "ellipsis") { model.sheet = .actions }
                    .disabled(model.detail == nil)
            }
        }
        .undoBar($model.toast) { await model.undoLast() }
        .sheet(item: $model.sheet) { sheet($0) }
        .alert(confirmTitle, isPresented: Binding { confirming != nil } set: { if !$0 { confirming = nil } }, presenting: confirming) { action in
            Button(action.title, role: .destructive) { Task { await model.perform(action) } }
            Button("Keep it", role: .cancel) {}
        } message: { action in
            Text(action == .cancelRewatch
                ? "What you've ticked this time round goes. Your first run stays."
                : "Its dates, ratings and notes go too.")
        }
        .task { await model.load() }
        .task { await pair.refreshIfStale() }
        .task(id: "\(model.season)-\(model.seasons.count)") { await model.loadSeason() }
    }

    private var confirmTitle: String { confirming == .cancelRewatch ? "Stop this rewatch?" : "Take this season back?" }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 0) {
            ShowHeader(model: model, name: name, posterPath: model.detail?.poster_path ?? entry?.posterPath, state: state,
                       pane: Binding { pane } set: { chosenPane = $0 })
                .background { theme.ground.allowsHitTesting(false) }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fold.limit = max(0, $0 - barHeight) }
            if pane == .episodes, model.detail != nil { SeasonBar(model: model) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
        .modifier(Folded(fold: fold))
        .overlay(alignment: .top) {
            FoldedBarGround(fold: fold).frame(height: barHeight).allowsHitTesting(false)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let detail = model.detail {
            if model.error != nil, !model.loading {
                StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20)
            }
            switch pane {
            case .episodes:
                if let shared = model.shared {
                    TogetherPanel(model: model, show: shared, name: pair.name)
                } else if let asked = pair.asking.first(where: { $0.tvId == String(tvId) }) {
                    TogetherAsk(show: asked, name: pair.name)
                }
                SeasonEpisodes(model: model)
            case .about:
                ShowAbout(detail: detail, log: model.log) { best in
                    chosenPane = .episodes
                    model.choose(best.season)
                }
                .padding(.top, 20)
            }
        } else if let error = model.error, !model.loading {
            ErrorStateView(message: error) { Task { await model.load() } }.padding(.horizontal, -20)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach([320, 300, 340, 210], id: \.self) { SkeletonBlock(height: 16, width: $0, radius: 6) }
                SlowServerLine()
            }
            .padding(.top, 24)
        }
    }

    /// Opens a season with the next episode a third of the way down, or at its top.
    private func place(_ proxy: ScrollViewProxy) {
        fold.placing = true
        let next = model.next.map { "\($0.season)-\($0.episode)" }
        // With someone, the way to log it is at the top.
        let row = pane == .episodes && model.shared == nil ? model.episodes[model.season]?.first { $0.diaryKey == next && $0.episode_number > 3 }?.diaryKey : nil
        Task {
            // The new list has to exist before we can point at a row in it.
            try? await Task.sleep(for: .milliseconds(20))
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { proxy.scrollTo(row ?? "top", anchor: row == nil ? .top : UnitPoint(x: 0.5, y: 0.33)) }
            try? await Task.sleep(for: .milliseconds(80))
            fold.placing = false
        }
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheet(_ sheet: ShowModel.Sheet) -> some View {
        switch sheet {
        case .actions:
            ShowActionsSheet(
                title: name, link: link,
                actions: TVShowPageLogic.actions(
                    state: state, season: model.season, seasonCount: model.strip.bars.count, seasonDone: model.isDone(model.season),
                    isFavourite: model.log.favourite, onWatchlist: model.log.onWatchlist
                )
            ) { action in
                switch action {
                case .cancelRewatch, .unmarkSeason: confirming = action
                default: Task { await model.perform(action) }
                }
            }
        case .who(let ep):
            WhoSheet(title: name, episode: "episode \(ep.episode_number)", name: pair.name) { both in
                Task { if both { await model.markTogether(ep) } else { await model.logOnly(ep) } }
            }
        case .rateShow:
            LogDetailsSheet(subject: subject(nil), mode: .rate, initial: LogDetailsDraft(rating: model.log.rating > 0 ? model.log.rating : nil), showsRating: true) {
                try await model.rate($0.rating ?? 0)
            }
        case .new(let ep, let pickDay):
            LogDetailsSheet(subject: subject(ep), mode: .new, showsRating: true, calendarOpen: pickDay) { try await model.log(ep, draft: $0) }
        case .edit(let ep):
            let key = ep.diaryKey
            LogDetailsSheet(
                subject: subject(ep), mode: .edit,
                initial: LogDetailsDraft(
                    day: model.log.watchedAt[key].map { WatchDay.from($0) } ?? .today,
                    rating: model.log.ratings[key].map { $0 / 2 }, note: model.log.notes[key] ?? ""
                ),
                showsRating: true,
                again: { Task { await model.watchAgain(ep) } },
                remove: { Task { await model.removeWatch(ep) } }
            ) { try await model.edit(ep, draft: $0) }
        }
    }

    private func subject(_ ep: TVEpisode?) -> LogDetailsSubject {
        LogDetailsSubject(
            title: name,
            subtitle: ep.map { ep in ["S\(ep.season_number ?? 0) E\(ep.episode_number)", ep.name].compactMap { $0 }.joined(separator: ", ") }
                ?? "The whole show",
            posterPath: model.detail?.poster_path
        )
    }
}
