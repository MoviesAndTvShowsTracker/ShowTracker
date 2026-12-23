import SwiftUI

/// The top of a show you share: who's ahead, the season for two, and the one thing to press.
struct TogetherPanel: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(TogetherMode.key) private var together = false
    let model: ShowModel
    let show: PairShow
    let name: String
    @State private var touched: Int?
    @State private var waves = 0
    /// Just pressed. The button already names the next episode, so a double tap would log that too.
    @State private var resting = false
    @AccessibilityFocusState private var onStrip: Bool

    var body: some View {
        let standing = show.standing, all = model.episodes[model.season] ?? [], seen = Set(show.theirs?.seen ?? [])
        let words = touched.flatMap { number in all.first { $0.episode_number == number } }.map { about($0, seen) }
            ?? Words(title: PairWords.finding(standing, name), detail: detail(standing))
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.title)
                    .houseText(.heading)
                    .foregroundStyle(theme.fill)
                    .lineLimit(2)
                HStack(spacing: 7) {
                    Text(words.detail).houseText(.body).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                    if let rating = words.rating { SeatRow(rating: rating / 2, size: 12).transition(.opacity) }
                }
            }
            // Room for two lines, so the seats below don't jump while you slide.
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            .contentTransition(.opacity)
            .animation(MarqueeMotion.reduced, value: words)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pair-finding")
            if !all.isEmpty {
                let numbers = PairStrip.window(all.map(\.episode_number), around: model.next?.season == model.season ? model.next?.episode : nil)
                PairStrip(episodes: numbers, mine: numbersSeen(model.log.watched), theirs: numbersSeen(seen), touched: $touched, waves: waves,
                          name: name, spoken: "\(words.title). \(words.detail)", start: model.next?.episode ?? 1)
                    .accessibilityFocused($onStrip)
                    .padding(.top, 8)
                    .padding(.horizontal, -4)
                HStack(spacing: 18) {
                    Key(colour: theme.seat, title: "You")
                    Key(colour: theme.fill, title: name)
                }
                .padding(.top, 4)
                .accessibilityHidden(true)
            }
            buttons(standing).padding(.top, 14)
        }
        .padding(.top, 18)
        .padding(.bottom, 12)
        // Say what they asked about, then go back to how things stand.
        .task(id: touched) {
            guard touched != nil, !voiceOver, (try? await Task.sleep(for: .seconds(4))) != nil else { return }
            touched = nil
        }
        .onChange(of: onStrip) { if !onStrip { touched = nil } }
        .onChange(of: model.season) { touched = nil }
        .onChange(of: bothFinished(all, seen)) { _, done in if done { waves += 1 } }
    }

    private struct Words: Equatable {
        let title: String
        let detail: String
        var rating: Double?
    }

    // MARK: - What it says

    /// One episode you're touching.
    private func about(_ ep: TVEpisode, _ seen: Set<String>) -> Words {
        let title = "\(ep.episode_number). \(ep.name ?? "Episode \(ep.episode_number)")"
        let rating = show.theirs?.ratings?[ep.diaryKey]
        switch (model.log.watched.contains(ep.diaryKey), seen.contains(ep.diaryKey)) {
        case (true, true): return Words(title: title, detail: rating == nil ? "You've both seen it." : "You've both seen it. \(name) gave it", rating: rating)
        case (true, false): return Words(title: title, detail: "You've seen it. \(name) hasn't yet.")
        case (false, true): return Words(title: title, detail: "\(name) has seen it.")
        case (false, false): return Words(title: title, detail: ep.hasAired ? "Neither of you yet." : "Airs \(EpisodeRow.airDate(ep.air_date)).")
        }
    }

    private func detail(_ standing: Standing) -> String {
        switch standing {
        case .step(let next):
            if let ep = episode(next), !ep.hasAired { return "Next is \(line(next)), \(EpisodeRow.airDate(ep.air_date))." }
            return "Next is \(line(next))."
        case .ahead: return show.mine?.next.map { "Next for you is \(line($0))." } ?? ""
        case .behind: return show.theirs?.next.map { "\(name)'s next is \(line($0))." } ?? ""
        case .done: return "Nothing left to watch for now."
        case .apart: return "You'll line up again once they're done."
        }
    }

    /// "episode 5, Forks", or with its season when that isn't the one on screen.
    private func line(_ next: EpisodePointer) -> String {
        [place(next), episode(next)?.name ?? next.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func place(_ next: EpisodePointer) -> String {
        next.season == model.season ? "episode \(next.episode)" : "S\(next.season) E\(next.episode)"
    }

    private func episode(_ next: EpisodePointer) -> TVEpisode? {
        model.episodes[next.season]?.first { $0.episode_number == next.episode }
    }

    private func numbersSeen(_ keys: Set<String>) -> Set<Int> {
        Set(keys.compactMap(EpisodePointer.init(key:)).filter { $0.season == model.season }.map(\.episode))
    }

    private func bothFinished(_ all: [TVEpisode], _ seen: Set<String>) -> Bool {
        !all.isEmpty && all.allSatisfy { model.log.watched.contains($0.diaryKey) && seen.contains($0.diaryKey) }
    }

    // MARK: - What to press

    @ViewBuilder
    private func buttons(_ standing: Standing) -> some View {
        switch standing {
        case .step(let next):
            if let ep = episode(next), ep.hasAired {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    Button("We watched \(place(next))") { press(ep) { await model.markTogether(ep) } }
                        .buttonStyle(HousePillStyle(wide: true))
                        .accessibilityIdentifier("we-watched")
                    Button("Just me") { press(ep) { await model.logOnly(ep) } }
                        .buttonStyle(HousePillStyle(kind: .soft, wide: typeSize.isAccessibilitySize))
                        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                }
            }
        case .ahead(let count):
            if let next = show.mine?.next, let ep = episode(next), ep.hasAired {
                Button("I watched \(place(next))") { press(ep) { await model.logOnly(ep) } }.buttonStyle(HousePillStyle(wide: true))
                // Not when they've skipped ahead: catching up on what they've seen wouldn't get you there.
                if model.gap(from: next, to: show.theirs?.next) == count {
                    Hint(count > 1 ? "Then \(count - 1) more and you're in step" : "Then you're in step")
                }
            }
        case .behind, .done:
            Button(standing == .done ? "What's next for you both" : "See what else fits you both") {
                together = true
                AppRouter.shared.open(.home)
            }
            .buttonStyle(HousePillStyle(kind: .soft, wide: true))
            if case .behind = standing { Hint("\(name) can see you're ahead") }
        case .apart: EmptyView()
        }
    }

    /// Logs it, and says what just happened on the strip.
    private func press(_ ep: TVEpisode, _ log: @escaping () async -> Void) {
        guard !resting else { return }
        resting = true
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            resting = false
        }
        Task { await log() }
        if ep.season_number == model.season, !voiceOver { touched = ep.episode_number }
    }
}

/// They'd like to share this one. It starts when you say yes too.
struct TogetherAsk: View {
    @Environment(\.marqueeTheme) private var theme
    let show: PairShow
    let name: String
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(name) wants to share this").houseText(.heading).foregroundStyle(theme.ink)
            Text("You'd see how far each other is, and either of you could log an episode for you both.")
                .houseText(.body).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            BusyButton(title: "Share it too", busy: busy) {
                busy = true
                defer { busy = false }
                do { try await PairStore.shared.share(show.tvId, true) } catch {
                    Haptics.error()
                    Feedback.failed("Couldn't change that. Try again.")
                }
            }
        }
        .padding(.vertical, 18)
    }
}

private struct Hint: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).houseText(.caption).foregroundStyle(theme.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 40)
    }
}

private struct Key: View {
    @Environment(\.marqueeTheme) private var theme
    let colour: Color
    let title: String

    var body: some View {
        HStack(spacing: 7) {
            SeatShape().fill(colour).frame(width: 11, height: 12.5)
            Text(title).houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
        }
    }
}
