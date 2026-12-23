import SwiftUI

/// A film: log it, see every time you've watched it, then what it's about.
struct MovieDetailView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let movieId: Int

    @State private var model: FilmModel

    init(movieId: Int) {
        self.movieId = movieId
        _model = State(initialValue: FilmModel(id: movieId))
    }

    private var entry: LibraryEntry? { LibraryStore.shared.entry(LibraryEntry.key(.movie, String(movieId))) }
    private var name: String { model.detail?.displayTitle ?? entry?.title ?? " " }
    private var unreleased: Bool { FilmPageLogic.isUnreleased(model.detail?.release_date, today: .now, calendar: .house) }

    var body: some View {
        PicturePage(title: name, height: 340, refresh: { await model.load() }) {
            TitleArtImage(title: .film(movieId), name: "", posterPath: model.detail?.poster_path ?? entry?.posterPath, size: "w1280")
        } content: {
            content
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Share", systemImage: "square.and.arrow.up") { model.sheet = .share }.disabled(model.detail == nil)
            }
        }
        .undoBar($model.toast, action: { model.rateLast() }) { await model.undoLast() }
        .sheet(item: $model.sheet) { sheet($0) }
        .task { await model.load() }
    }

    @ViewBuilder
    private var content: some View {
        Text(name)
            .houseText(.title)
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if let detail = model.detail {
            Text(facts(detail)).houseText(.body).foregroundStyle(theme.muted).padding(.top, 2)
            if model.error != nil, !model.loading {
                StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20).padding(.top, 8)
            }
            buttons.padding(.top, 16)
            FilmWatches(count: model.count, plays: model.plays) { model.sheet = .edit($0) }
                .padding(.top, model.count > 0 ? 26 : 0)
            TitleAbout(
                id: movieId, kind: .movie, name: name, overview: detail.overview, credits: detail.credits, similar: detail.similar?.results ?? []
            ) {}
            .padding(.top, 26)
        } else if let error = model.error, !model.loading {
            ErrorStateView(message: error) { Task { await model.load() } }.padding(.horizontal, -20)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                SkeletonBlock(height: 16, width: 200, radius: 6)
                SkeletonBlock(height: 52, radius: 26)
                ForEach([320, 300, 210], id: \.self) { SkeletonBlock(height: 16, width: $0, radius: 6) }
                SlowServerLine()
            }
            .padding(.top, 10)
        }
    }

    private func facts(_ detail: MovieDetail) -> String {
        let director = (detail.credits?.crew ?? []).first { $0.job == "Director" }?.name
        let when = unreleased ? "Out \(EpisodeRow.airDate(detail.release_date))" : detail.year
        let length = detail.runtime.flatMap { $0 > 0 ? MediaMetaLine.formatRuntime($0) : nil }
        return [when, length, director].compactMap { $0 }.joined(separator: ", ")
    }

    private var buttons: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if unreleased {
                Button(model.onWatchlist ? "On your watchlist" : "Add to watchlist") {
                    Task { await model.setWatchlist(!model.onWatchlist) }
                }
                .buttonStyle(HousePillStyle(kind: model.onWatchlist ? .soft : .fill, wide: true))
            } else {
                Button { Task { await model.watched() } } label: {
                    Label(model.count > 0 ? "Watched again" : "Watched", systemImage: "checkmark").lineLimit(1).minimumScaleFactor(0.6)
                }
                .buttonStyle(HousePillStyle(kind: .fill, wide: true))
                .contextMenu {
                    Button("Rate and note", systemImage: "square.and.pencil") { model.sheet = .new(pickDay: false) }
                    Button("Pick a day", systemImage: "calendar") { model.sheet = .new(pickDay: true) }
                }
            }
            HStack(spacing: 10) {
                RoundToggle(on: model.favourite, symbol: "heart", label: "Favourite") { Task { await model.toggleFavourite() } }
                if !unreleased {
                    RoundToggle(on: model.onWatchlist, symbol: "bookmark", label: "Watchlist") { Task { await model.setWatchlist(!model.onWatchlist) } }
                }
            }
        }
        .disabled(!model.ready)
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheet(_ sheet: FilmModel.Sheet) -> some View {
        let subject = LogDetailsSubject(title: name, subtitle: model.detail?.year, posterPath: model.detail?.poster_path)
        switch sheet {
        case .share:
            let rated = model.plays.first { $0.stars > 0 }
            ShareSheet(picture: .film(
                id: movieId, title: name, facts: model.detail.map(facts) ?? "", posterPath: model.detail?.poster_path, count: model.count,
                stars: rated?.stars, date: (rated ?? model.plays.first)?.date
            ))
        case .new(let pickDay):
            LogDetailsSheet(subject: subject, mode: .new, showsRating: true, calendarOpen: pickDay) { try await model.add($0) }
        case .edit(let play):
            LogDetailsSheet(
                subject: subject, mode: .edit,
                initial: LogDetailsDraft(day: play.date.map { WatchDay.from($0) } ?? .today, rating: play.stars > 0 ? play.stars : nil, note: play.noteText ?? ""),
                showsRating: true,
                remove: { Task { await model.remove(play: play.id) } }
            ) { try await model.edit(play, $0) }
        }
    }
}

/// A round button that lights when it's on.
struct RoundToggle: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let on: Bool
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "\(symbol).fill" : symbol)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(on ? theme.seat : theme.ink)
                .symbolEffect(.bounce, options: .speed(1.6), value: reduceMotion ? false : on)
                .frame(width: 52, height: 52)
                .background(theme.soft, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
