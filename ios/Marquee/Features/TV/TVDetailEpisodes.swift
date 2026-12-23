import SwiftUI

/// One season's episodes. The page scrolls; this is what's in it.
struct SeasonEpisodes: View {
    @Environment(\.marqueeTheme) private var theme
    let model: ShowModel

    var body: some View {
        if let episodes = model.episodes[model.season] {
            let theirs = Set(model.shared?.theirs?.seen ?? [])
            LazyVStack(spacing: 0) {
                ForEach(episodes, id: \.diaryKey) { ep in
                    EpisodeRow(model: model, ep: ep, theySawIt: theirs.contains(ep.diaryKey)).id(ep.diaryKey)
                }
                if model.season == model.lastSeason, let specials = model.specials {
                    SpecialsRow(count: specials.episodeCount) { model.choose(0) }
                }
            }
            // A fresh list per season. Shared, the last season's rows linger unseen and take the first tap.
            .id(model.season)
        } else if model.missingSeasons.contains(model.season) {
            ErrorStateView(message: "Check your connection and have another go.") { Task { await model.loadSeason() } }
                .padding(.horizontal, -20)
        } else {
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 12) {
                        SkeletonBlock(height: 14, width: 18, radius: 5)
                        SkeletonBlock(height: 16, width: [190, 140, 220, 165][row % 4], radius: 6)
                        Spacer()
                        SkeletonBlock(height: 28, width: 28, radius: 14)
                    }
                    .frame(height: 54)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading episodes")
        }
    }
}

private struct SpecialsRow: View {
    @Environment(\.marqueeTheme) private var theme
    let count: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack {
                Text("Specials").houseText(.row).foregroundStyle(theme.ink)
                Spacer()
                Text(count.formatted()).houseText(.caption).foregroundStyle(theme.muted)
                Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).foregroundStyle(theme.muted)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("They don't count towards your progress")
    }
}

struct EpisodeRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: ShowModel
    let ep: TVEpisode
    /// The person you share this show with.
    var theySawIt = false

    private var key: String { ep.diaryKey }
    private var watched: Bool { model.log.watched.contains(key) }
    private var seen: Bool { watched || (model.log.plays[key] ?? 0) > 0 }
    private var name: String { ep.name.flatMap { $0.isEmpty ? nil : $0 } ?? "Episode \(ep.episode_number)" }
    private var stars: Double { (model.log.ratings[key] ?? 0) / 2 }

    /// They have and you haven't.
    private var theySaw: Bool { !watched && theySawIt }

    var body: some View {
        let next = model.isNext(ep)
        Button { Task { await model.tap(ep) } } label: {
            HStack(spacing: 12) {
                Text(ep.episode_number.formatted())
                    .houseText(.caption)
                    .monospacedDigit()
                    .foregroundStyle(theme.muted)
                    .frame(minWidth: 24, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .houseText(watched ? .body : .row)
                        .foregroundStyle(watched || !ep.hasAired ? theme.muted : theme.ink)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    if let note = model.log.notes[key] {
                        Text(note).houseText(.caption).foregroundStyle(theme.muted).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if theySaw, !typeSize.isAccessibilitySize {
                    Text("\(PairStore.shared.name)'s seen it").houseText(.caption).foregroundStyle(theme.muted).lineLimit(1).frame(maxWidth: 130, alignment: .trailing).fixedSize()
                }
                if stars > 0, !typeSize.isAccessibilitySize { SeatRow(rating: stars, size: 11) }
                mark(next: next)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 54)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { menu } preview: { EpisodePreview(ep: ep, name: name) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(watched ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(spoken(next: next))
        .accessibilityHint(hint)
        .accessibilityIdentifier("episode-\(key)")
        .accessibilityActions { menu }
    }

    @ViewBuilder
    private func mark(next: Bool) -> some View {
        if ep.hasAired {
            let plays = model.log.plays[key] ?? 0
            ZStack {
                Circle().strokeBorder(next ? theme.seat : theme.muted.opacity(0.5), lineWidth: next ? 2.5 : 1.8)
                if watched {
                    Circle().fill(theme.fill).transition(pop)
                    Group {
                        if plays > 1, !model.log.isRewatching {
                            Text("\(plays)×").houseText(.small).dynamicTypeSize(.large)
                        } else {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        }
                    }
                    .foregroundStyle(theme.onFill)
                    .transition(.opacity)
                }
            }
            .frame(width: 30, height: 30)
            .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.seat, value: watched)
        } else {
            Text(Self.airDate(ep.air_date))
                .houseText(.caption)
                .foregroundStyle(theme.muted)
                .fixedSize()
        }
    }

    private var pop: AnyTransition { reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity) }

    @ViewBuilder
    private var menu: some View {
        if ep.hasAired {
            if !watched {
                Button("Just this one", systemImage: "checkmark") { Task { await model.logOnly(ep) } }
            }
            if seen {
                Button("Rate and note", systemImage: "square.and.pencil") { model.sheet = .edit(ep) }
                if !model.log.isRewatching {
                    Button("Watch again", systemImage: "arrow.clockwise") { Task { await model.watchAgain(ep) } }
                }
            } else if !model.log.isRewatching {
                Button("Rate and note", systemImage: "square.and.pencil") { model.sheet = .new(ep, pickDay: false) }
                Button("Pick a day", systemImage: "calendar") { model.sheet = .new(ep, pickDay: true) }
            }
        }
    }

    private func spoken(next: Bool) -> String {
        var parts = ["Episode \(ep.episode_number), \(name)"]
        if !ep.hasAired { parts.append("airs \(Self.airDate(ep.air_date))") }
        else if watched { parts.append("watched") }
        else if next { parts.append("up next") }
        if theySaw { parts.append("\(PairStore.shared.name) has seen it") }
        if stars > 0 { parts.append(SeatScale.spoken(stars)) }
        if let note = model.log.notes[key] { parts.append("note: \(note)") }
        return parts.joined(separator: ", ")
    }

    private var hint: String {
        if !ep.hasAired { return "" }
        if watched { return model.log.isRewatching ? "Takes it out of this rewatch" : "Opens what you logged" }
        return TVShowPageLogic.isAhead(ep, of: model.next) ? "Logs everything up to here" : "Logs it"
    }

    static func airDate(_ raw: String?) -> String {
        guard let raw, let day = HomeFeedLogic.day(raw, .house) else { return "Soon" }
        let thisYear = Calendar.house.isDate(day, equalTo: .now, toGranularity: .year)
        return day.formatted(thisYear ? .house.day().month(.abbreviated) : .house.day().month(.abbreviated).year())
    }
}

/// Press and hold: the picture and what it's about, kept off the list so nothing is spoiled.
private struct EpisodePreview: View {
    @Environment(\.colorScheme) private var scheme
    let ep: TVEpisode
    let name: String

    var body: some View {
        let theme = MarqueeTheme.resolve(colorScheme: scheme)
        VStack(alignment: .leading, spacing: 0) {
            CachedAsyncImage(url: AppConfig.backdropURL(path: ep.still_path, size: "w780"), title: name)
                .frame(width: 330, height: 186)
                .clipped()
            VStack(alignment: .leading, spacing: 6) {
                Text(name).houseText(.section).foregroundStyle(theme.ink)
                Text([EpisodeRow.airDate(ep.air_date), ep.runtime.flatMap { $0 > 0 ? MediaMetaLine.formatRuntime($0) : nil }]
                    .compactMap { $0 }.joined(separator: ", "))
                    .houseText(.caption).foregroundStyle(theme.muted)
                if let story = ep.overview, !story.isEmpty {
                    Text(story).houseText(.caption).foregroundStyle(theme.ink).lineLimit(6)
                }
            }
            .padding(18)
        }
        .frame(width: 330, alignment: .leading)
        .background(theme.ground)
        .environment(\.marqueeTheme, theme)
    }
}
