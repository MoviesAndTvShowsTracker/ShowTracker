import SwiftUI

/// "Where did you get to?" One show at a time. Just starting is already chosen, so you can tap straight through.
struct StarterPositionView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: StarterModel
    let show: MediaItem
    let place: Int
    @State private var season = 1
    @State private var episodes: [Int: [TVEpisode]] = [:]
    @State private var missing = false

    private var last: Bool { place == model.picks.count - 1 }

    var body: some View {
        let seasons = model.seasons(of: show.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if seasons.count > 1 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Season \(season)").houseText(.heading).foregroundStyle(theme.ink)
                        SeasonStrip(model: SeasonStripModel(seasons: seasons, watchedKeys: model.watchedKeys(of: show.id)), selected: Binding(
                            get: { season },
                            set: { season = $0; model.positions[show.id] = StarterModel.start(of: $0, in: seasons.map(\.number)) }
                        ))
                    }
                }
                list(seasons)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .top, spacing: 0) { bar }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(last ? "Go to Home" : "Next") {
                if last { Haptics.thud(); model.leaveForHome() } else { Haptics.tick(); model.next() }
            }
            .buttonStyle(HousePillStyle(wide: true))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(theme.ground)
        }
        .task(id: model.details[show.id]?.id) {
            await model.load(show.id)
            let numbers = model.seasons(of: show.id).map(\.number)
            guard let first = numbers.first else { return }
            // Coming back to one already answered.
            season = model.positions[show.id].map { at in
                at.episode == .max ? numbers.first { $0 > at.season } ?? at.season : at.season
            } ?? first
        }
        .task(id: [season, model.details[show.id] == nil ? 0 : 1]) { await loadSeason() }
    }

    private var bar: some View {
        HStack {
            Button { Haptics.tick(); model.back() } label: {
                Image(systemName: "chevron.backward").font(.body.weight(.bold)).foregroundStyle(theme.ink).frame(width: 44, height: 44).background(theme.soft, in: Circle())
            }
            .buttonStyle(PressablePosterStyle())
            .accessibilityLabel("Back")
            Spacer()
            if model.picks.count > 1 {
                Text("\(place + 1) of \(model.picks.count)").houseText(.caption).monospacedDigit().foregroundStyle(theme.muted)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(theme.ground)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            CachedAsyncImage(url: AppConfig.posterURL(path: show.poster_path), title: show.displayTitle)
                .frame(width: 84, height: 126)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Where did you get to?").houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Text(show.displayTitle).houseText(.body).foregroundStyle(theme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func list(_ seasons: [SeasonInfo]) -> some View {
        let at = model.positions[show.id]
        let start = StarterModel.start(of: season, in: seasons.map(\.number))
        VStack(spacing: 0) {
            row("Just starting" + (start == nil ? "" : " season \(season)"), number: nil, on: at == start) { choose(start) }
            if let all = episodes[season] {
                ForEach(all, id: \.diaryKey) { ep in
                    let here = EpisodePointer(season: season, episode: ep.episode_number)
                    row(ep.name.flatMap { $0.isEmpty ? nil : $0 } ?? "Episode \(ep.episode_number)", number: ep.episode_number,
                        on: at.map { $0.season > season || ($0.season == season && $0.episode >= ep.episode_number) } ?? false,
                        chosen: at == here, aired: ep.hasAired) { choose(here) }
                }
            } else if missing || model.missing.contains(show.id) {
                ErrorStateView(message: "Couldn't load the episodes. You can carry on and set this later.") {
                    Task { await model.load(show.id); await loadSeason() }
                }
                .padding(.horizontal, -20)
            } else {
                ForEach(0..<6, id: \.self) { n in
                    HStack { SkeletonBlock(height: 16, width: [190, 140, 220][n % 3], radius: 6); Spacer() }.frame(height: 54)
                }
                .accessibilityHidden(true)
            }
        }
    }

    /// Everything up to the one you tap fills in.
    private func row(_ title: String, number: Int?, on: Bool, chosen: Bool? = nil, aired: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let number { Text(number.formatted()).houseText(.caption).monospacedDigit().foregroundStyle(theme.muted).frame(minWidth: 24, alignment: .leading) }
                Text(title)
                    .houseText(chosen ?? on ? .row : .body)
                    .foregroundStyle(aired ? theme.ink : theme.muted)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    Circle().strokeBorder(theme.muted.opacity(0.5), lineWidth: 1.8)
                    if on {
                        Circle().fill(theme.fill)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.onFill)
                    }
                }
                .frame(width: 26, height: 26)
                .opacity(aired ? 1 : 0)
            }
            .frame(minHeight: 54)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .contentShape(Rectangle())
            .animation(MarqueeMotion.reduced, value: on)
        }
        .buttonStyle(PressableRowStyle())
        .disabled(!aired)
        .accessibilityLabel(number.map { "Episode \($0), \(title)" } ?? title)
        .accessibilityAddTraits(chosen ?? on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(number == nil || !aired ? "" : "The last one you watched")
    }

    private func choose(_ pointer: EpisodePointer?) {
        guard model.positions[show.id] != pointer else { return }
        model.positions[show.id] = pointer
        Haptics.seat()
    }

    private func loadSeason() async {
        let number = season
        guard episodes[number] == nil, model.details[show.id] != nil else { return }
        missing = false
        if let found = await model.season(number, of: show.id) { episodes[number] = found } else if !Task.isCancelled { missing = number == season }
    }
}
