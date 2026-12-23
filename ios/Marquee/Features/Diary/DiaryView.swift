import SwiftUI

/// What you watched, by day, and everything you wrote about it.
struct DiaryView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        Group {
            if router.diaryNotes { NotesView(segments: segments($router.diaryNotes)) } else { CalendarView(segments: segments($router.diaryNotes)) }
        }
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func segments(_ notes: Binding<Bool>) -> HouseSegments<Bool> {
        HouseSegments(selection: notes, options: [(false, "Calendar"), (true, "Notes")])
    }
}

private struct CalendarView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    let segments: HouseSegments<Bool>

    @State private var model = DiaryModel()
    @State private var now = DiaryModel.index(of: .now)
    @State private var shown: Int? = DiaryModel.index(of: .now)
    /// The day you picked, or nil for the newest one with something on it.
    @State private var picked: Int?
    @State private var opened: Set<String> = []
    @State private var width: CGFloat = 0
    @State private var editing: DiaryActivityItem?
    @State private var removing: DiaryActivityItem?

    private static let years = 60
    private var month: Int { shown ?? now }
    private var motion: Animation { reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle }
    private var today: Int { Calendar.current.component(.day, from: .now) }

    var body: some View {
        let page = model.month(month)
        let day = picked ?? page.newestDay ?? (month == now ? today : nil)
        VStack(spacing: 0) {
            header(page)
            segments.padding(.horizontal, 20).padding(.vertical, 8)
            ScrollViewReader { reader in
                List {
                    VStack(spacing: 0) {
                        weekdays
                        pager(day)
                    }
                    .plainRow()
                    .id("top")
                    if let error = model.error {
                        if model.isLoaded(month) {
                            StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.top, 14).plainRow()
                        } else {
                            ErrorStateView(message: error) { Task { await model.open(month, force: true) } }.plainRow()
                        }
                    }
                    if let day { rows(page, day) }
                    Color.clear.frame(height: 24).plainRow().accessibilityHidden(true)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 0)
                .refreshable { await model.open(month, force: true) }
                .onChange(of: router.toTop[.diary]) { withAnimation(MarqueeMotion.glide) { reader.scrollTo("top", anchor: .top) } }
            }
        }
        .task(id: month) { await model.open(month) }
        .onAppear { now = DiaryModel.index(of: .now) }
        .onChange(of: month) {
            Haptics.tick()
            picked = nil
            opened = []
        }
        .sheet(item: $editing) { item in EditLogSheet(item: item) { await model.open(month, force: true) } }
        .confirmationDialog("Remove this from your diary?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } },
                            titleVisibility: .visible, presenting: removing) { item in
            Button("Remove", role: .destructive) { remove(item) }
        } message: { item in
            Text(item.noteText.isEmpty ? "Your rating goes with it." : item.stars > 0 ? "Your rating and your note go with it." : "Your note goes with it.")
        }
    }

    // MARK: - Month

    private func header(_ page: MonthModel) -> some View {
        HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(page.start.formatted(.dateTime.month(.wide))).houseText(.title).foregroundStyle(theme.ink)
                if month / 12 != now / 12 {
                    Text(String(month / 12)).houseText(.section).foregroundStyle(theme.muted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if month != now {
                Button("Today") { go(to: now) }
                    .houseText(.caption)
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(theme.soft, in: Capsule())
                    .buttonStyle(.plain)
                    .transition(.opacity)
            }
            step("chevron.left", "Previous month", by: -1)
            step("chevron.right", "Next month", by: 1).disabled(month >= now).opacity(month >= now ? 0.4 : 1)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(minHeight: 52)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .animation(motion, value: month)
    }

    private func step(_ icon: String, _ label: String, by change: Int) -> some View {
        Button { go(to: month + change) } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.ink)
                .frame(width: 44, height: 44)
                .background(theme.soft, in: Circle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel(label)
    }

    private var weekdays: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        return HStack(spacing: MonthGrid.gap) {
            ForEach(0..<7, id: \.self) { Text(symbols[($0 + first) % 7]).houseText(.small).frame(maxWidth: .infinity) }
        }
        .foregroundStyle(theme.muted)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, MonthGrid.margin)
        .padding(.vertical, 6)
        .accessibilityHidden(true)
    }

    private func pager(_ day: Int?) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach((now - Self.years * 12)...now, id: \.self) { index in
                    MonthGrid(month: model.month(index), selected: index == month ? day : nil, today: index == now ? today : nil) { number in
                        guard number != day else { return }
                        Haptics.tick()
                        withAnimation(motion) {
                            picked = number
                            opened = []
                        }
                    }
                    .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $shown)
        .defaultScrollAnchor(.trailing)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .frame(height: MonthGrid.height(width: width, month: model.month(month)), alignment: .top)
        .padding(.vertical, 3)
        .animation(motion, value: month)
    }

    private func go(to index: Int) {
        withAnimation(reduceMotion ? nil : MarqueeMotion.glide) { shown = min(index, now) }
    }

    // MARK: - Day

    @ViewBuilder
    private func rows(_ page: MonthModel, _ day: Int) -> some View {
        let rows = page.rows(on: day)
        Text(month == now && day == today ? "Today" : page.date(day, .current).formatted(.dateTime.weekday(.wide).day()))
            .houseText(.heading)
            .foregroundStyle(theme.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 4)
            .plainRow()
        if rows.isEmpty, model.isLoaded(month) {
            Text(month == now && day == today ? "Nothing logged yet." : "Nothing logged that night.")
                .houseText(.body)
                .foregroundStyle(theme.muted)
                .padding(.horizontal, 20)
                .plainRow()
        }
        ForEach(rows) { row in
            if row.logs.count == 1 {
                log(row.first, LogRow(posterPath: row.first.posterPath, title: row.title, detail: row.detail, stars: row.first.stars, note: row.first.noteText))
            } else {
                let open = opened.contains(row.id)
                Button {
                    Haptics.tick()
                    withAnimation(motion) { opened.formSymmetricDifference([row.id]) }
                } label: {
                    LogRow(posterPath: row.first.posterPath, title: row.title, detail: row.detail, open: open)
                }
                .buttonStyle(.plain)
                .accessibilityHint(open ? "Hides the episodes" : "Shows the episodes")
                .plainRow()
                if open {
                    ForEach(row.logs) { item in
                        log(item, LogRow(posterPath: nil, title: item.line, detail: "", stars: item.stars, note: item.noteText))
                    }
                }
            }
        }
    }

    private func log(_ item: DiaryActivityItem, _ row: LogRow) -> some View {
        Button { if let route = item.route { router.paths[.diary, default: NavigationPath()].append(route) } } label: { row }
            .buttonStyle(.plain)
            .plainRow()
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Remove") { if item.noteText.isEmpty, item.stars == 0 { remove(item) } else { removing = item } }.tint(theme.seat)
                if item.canEdit { Button("Edit") { editing = item }.tint(theme.fill) }
            }
    }

    private func remove(_ item: DiaryActivityItem) {
        Haptics.seat()
        Task { await model.remove(item, from: month) }
    }
}

/// A line in the day's list. No poster means it sits under the show above it.
private struct LogRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let posterPath: String?
    let title: String
    let detail: String
    var stars = 0.0
    var note = ""
    /// Set on a show with several episodes that day.
    var open: Bool?

    var body: some View {
        HStack(spacing: 14) {
            if let posterPath {
                CachedAsyncImage(url: AppConfig.posterURL(path: posterPath, size: "w154"))
                    .frame(width: 44, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: 44, height: 1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).houseText(posterPath == nil ? .body : .row).foregroundStyle(theme.ink)
                if !detail.isEmpty { Text(detail).houseText(.caption).foregroundStyle(theme.muted) }
                if !note.isEmpty {
                    Text(note).houseText(.caption).foregroundStyle(theme.ink).lineLimit(2).padding(.top, 2).accessibilityLabel("Your note: \(note)")
                }
                if typeSize.isAccessibilitySize, stars > 0 { SeatRow(rating: stars) }
            }
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize, stars > 0 { SeatRow(rating: stars) }
            if let open {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.muted)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Changes the day, rating or note of something already in the diary.
private struct EditLogSheet: View {
    let item: DiaryActivityItem
    let done: () async -> Void

    var body: some View {
        let day = item.date.map { WatchDay.from($0) } ?? .today
        LogDetailsSheet(
            subject: LogDetailsSubject(title: item.title ?? "", subtitle: item.isFilm ? nil : item.line, posterPath: item.posterPath),
            mode: .edit,
            initial: LogDetailsDraft(day: day, rating: item.stars > 0 ? item.stars : nil, note: item.note ?? ""),
            showsRating: true
        ) { draft in
            // Only what changed is sent, and a moved log keeps its time of day.
            let date = draft.day == day ? nil : draft.day.date(timeOf: item.date)
            let stars = draft.rating ?? 0
            let rating = abs(stars - item.stars) > 0.01 ? stars : nil
            if item.isFilm {
                _ = try await DiaryService.updateFilmPlay(playId: item.id, watchedAt: date, note: draft.note, rating: rating)
            } else if let show = item.mediaId, let season = item.seasonNumber, let episode = item.episodeNumber {
                _ = try await DiaryService.updateEpisodeLog(tvId: show, season: season, episode: episode, watchedAt: date, note: draft.note, rating: rating)
            }
            await done()
        }
    }
}

extension View {
    /// A list row with nothing of the system's own look.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear)
    }
}
