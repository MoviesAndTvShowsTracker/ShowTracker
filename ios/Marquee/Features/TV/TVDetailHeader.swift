import SwiftUI

enum ShowPane: Hashable { case episodes, about }

/// Picture, name and your rating, how far you are, and the Episodes and About switch.
struct ShowHeader: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: ShowModel
    let name: String
    let posterPath: String?
    let state: TVHeaderState
    @Binding var pane: ShowPane

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                // Shorter with someone, so the button that logs it stays clear of the undo bar.
                .frame(height: typeSize.isAccessibilitySize || model.shared != nil ? 170 : 248)
                .overlay { TitleArtImage(title: .show(model.tvId), name: "", posterPath: posterPath, size: "w1280") }
                .clipped()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                // ViewThatFits here reports the wrong height now and then, which left a gap above the page.
                if typeSize.isAccessibilitySize {
                    title.lineLimit(3)
                    corner
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        title.lineLimit(3).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        corner
                    }
                }
                Text(line)
                    .houseText(.body)
                    .monospacedDigit()
                    .foregroundStyle(theme.muted)
                    .contentTransition(.numericText())
                    .animation(MarqueeMotion.settle, value: line)
                    .allowsHitTesting(false)
                HouseSegments(selection: $pane, options: [(.episodes, "Episodes"), (.about, "About")])
                    .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
        }
    }

    private var title: some View {
        Text(name)
            .houseText(.title)
            .foregroundStyle(theme.ink)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isHeader)
    }

    /// Your rating once you've started. Before that, a way to save it for later.
    @ViewBuilder
    private var corner: some View {
        switch state {
        case .notStarted, .premieres:
            let saved = model.log.onWatchlist
            Button { Task { await model.watchlist(!saved) } } label: {
                Image(systemName: saved ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(saved ? theme.seat : theme.ink)
                    .frame(width: 44, height: 44)
                    .background(theme.soft, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressablePosterStyle())
            .disabled(model.detail == nil)
            .accessibilityLabel(saved ? "On your watchlist" : "Add to watchlist")
        default:
            Button { model.sheet = .rateShow } label: {
                SeatRow(rating: model.log.rating, size: 17)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressablePosterStyle())
            .accessibilityLabel(model.log.rating > 0 ? "Your rating, \(SeatScale.spoken(model.log.rating))" : "Rate this show")
            .accessibilityHint("Opens the rating sheet")
        }
    }

    private var line: String {
        guard let detail = model.detail else { return " " }
        let facts = TVShowPageLogic.factsLine(
            seasons: detail.number_of_seasons, first: detail.first_air_date, last: detail.last_air_date,
            ended: ["Ended", "Canceled"].contains(detail.status ?? "")
        )
        if case .premieres(let label) = state { return label }
        if pane == .about, !facts.isEmpty { return facts }
        return TVShowPageLogic.progressLine(
            state: state, watched: model.watchedCount, total: model.total, rewatch: model.log.rewatchNumber ?? 1,
            timesCompleted: model.log.tracking?.timesCompleted ?? 1, dropped: model.log.tracking?.status == "dropped", facts: facts
        )
    }
}

/// The strip, and which season you're looking at. Stays put while the picture folds away.
struct SeasonBar: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    let model: ShowModel

    var body: some View {
        let strip = model.strip
        VStack(alignment: .leading, spacing: 0) {
            if strip.style == .strip {
                SeasonStrip(model: strip, selected: Binding { model.season } set: { model.choose($0) }, finished: model.finished)
                    .dynamicTypeSize(.large)
            }
            // Side by side while they fit, one above the other when the text is large.
            let row = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            row {
                if strip.style == .menu {
                    Menu {
                        Picker("Season", selection: Binding { model.season } set: { model.choose($0) }) {
                            ForEach(strip.bars, id: \.season) { Text("Season \($0.season)").tag($0.season) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            name
                            Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.bold)).foregroundStyle(theme.muted)
                        }
                        .frame(minHeight: 44)
                    }
                } else {
                    // Words let a swipe through to the list underneath.
                    name.allowsHitTesting(false)
                }
                if !textSize.isAccessibilitySize { Spacer() }
                Text(count)
                    .houseText(.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.muted)
                    .contentTransition(.numericText())
                    .animation(MarqueeMotion.settle, value: count)
                    .allowsHitTesting(false)
            }
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, strip.style == .strip ? 8 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { theme.ground.allowsHitTesting(false) }
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1).allowsHitTesting(false) }
    }

    private var name: some View {
        Text(seasonName).houseText(.section).foregroundStyle(theme.ink).lineLimit(1)
    }

    private var seasonName: String {
        if model.season == 0 { return "Specials" }
        return model.detail?.seasons?.first { $0.season_number == model.season }?.name ?? "Season \(model.season)"
    }

    private var count: String {
        let total = model.seasons.first { $0.number == model.season }?.episodeCount ?? 0
        return total > 0 ? "\(min(model.watched(in: model.season), total)) of \(total)" : ""
    }
}
