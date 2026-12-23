import SwiftUI

/// The dial, the pick, and up to three more.
struct TonightSection: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("home.minutes") private var minutes = 60
    let candidates: [TonightCandidate]
    /// Who you watch with, when there's someone.
    var name: String?
    /// You're choosing for the two of you.
    @Binding var together: Bool
    let isDone: (TonightCandidate) -> Bool
    let onLog: (TonightCandidate) -> Void

    var body: some View {
        let result = TonightPicker.result(minutes: minutes, from: candidates)
        VStack(alignment: .leading, spacing: 0) {
            Text("What fits tonight?")
                .houseText(.title)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            if let name {
                HouseSegments(selection: $together, options: [(false, "Just me"), (true, "With \(name)")]).padding(.top, 10)
            }
            if !candidates.isEmpty { dial(result) }
            if let pick = result.pick {
                TonightCard(pick: pick, done: isDone(pick), pair: together) { onLog(pick) }
                also(result.also)
            } else if let quickest = result.quickest {
                nothing(quickest)
            } else {
                Text(together ? "Nothing left in step tonight." : "Nothing ready to watch tonight.")
                    .houseText(.row)
                    .foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(theme.tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.top, 16)
            }
        }
        .padding(.horizontal, 20)
        .task(id: candidates.map(\.id)) {
            // Look up the pictures the dial is most likely to land on before it gets there.
            for candidate in candidates.prefix(24) { _ = await TitleArt.shared.path(for: candidate.route) }
        }
    }

    private func dial(_ result: TonightResult) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(TonightPicker.label(minutes))
                    .houseText(.section)
                    .foregroundStyle(theme.fill)
                    .monospacedDigit()
                Spacer(minLength: 12)
                Text(count(result.count))
                    .houseText(.caption)
                    .foregroundStyle(theme.muted)
                    .monospacedDigit()
            }
            .padding(.top, name == nil ? 8 : 16)
            TimeDial(minutes: $minutes)
                .padding(.top, 8)
                .padding(.bottom, 16)
        }
    }

    private func count(_ n: Int) -> String {
        n == 0 ? "Nothing fits" : (n == 1 ? "1 title fits" : "\(n) titles fit") + (together ? " you both" : "")
    }

    @ViewBuilder
    private func also(_ items: [TonightCandidate]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        if !items.isEmpty {
            layout {
                ForEach(items) { item in
                    NavigationLink(value: item.route) { AlsoTile(item: item) }
                        .buttonStyle(PressablePosterStyle())
                }
                // Keeps one or two tiles the size of three.
                if !typeSize.isAccessibilitySize {
                    ForEach(items.count..<3, id: \.self) { _ in Color.clear.frame(height: 1) }
                }
            }
            .padding(.top, 12)
        }
    }

    private func nothing(_ quickest: TonightCandidate) -> some View {
        Button {
            let up = (Double(quickest.minutes) / Double(TonightPicker.step)).rounded(.up)
            withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle) {
                minutes = min(TonightPicker.range.upperBound, max(TonightPicker.range.lowerBound, Int(up) * TonightPicker.step))
            }
            Haptics.seat()
        } label: {
            Text("Nothing that short. Your quickest is \(quickest.title), \(TonightPicker.label(quickest.minutes)).")
                .houseText(.row)
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(theme.tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityHint("Moves the dial to fit it")
    }
}

private struct TonightCard: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pick: TonightCandidate
    let done: Bool
    let pair: Bool
    let onLog: () -> Void

    var body: some View {
        NavigationLink(value: pick.route) {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay {
                        TitleArtImage(title: pick.route, name: pick.title, posterPath: pick.posterPath)
                            .id(pick.id)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 1.06)),
                                removal: .opacity
                            ))
                    }
                    .clipped()
                    .overlay(alignment: .topLeading) {
                        Text("\(pick.minutes) min")
                            .houseText(.caption)
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0x1E080E).opacity(0.72), in: Capsule())
                            .padding(12)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(pick.title).houseText(.heading).foregroundStyle(theme.ink)
                    Text(pick.detail).houseText(.body).foregroundStyle(theme.muted)
                }
                .lineLimit(2)
                // Two names fading through each other read as a smudge.
                .transaction { $0.animation = nil }
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .padding(.leading, 18)
                .padding(.trailing, 88)
                .padding(.vertical, 14)
            }
            .background(theme.tint)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PressablePosterStyle())
        .overlay(alignment: .bottomTrailing) {
            LogCheck(done: done, label: pair ? "We watched \(pick.title)" : "Mark \(pick.title) watched", large: true, pair: pair, action: onLog)
                .padding(14)
        }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: pick)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tonight-pick")
    }
}

private struct AlsoTile: View {
    @Environment(\.marqueeTheme) private var theme
    let item: TonightCandidate

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(1.45, contentMode: .fit)
                .overlay { TitleArtImage(title: item.route, name: item.title, posterPath: item.posterPath, size: "w300").id(item.id) }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.bottom, 6)
            Text(item.title).houseText(.caption).fontWeight(.semibold).foregroundStyle(theme.ink)
            Text("\(item.minutes) min").houseText(.caption).foregroundStyle(theme.muted).monospacedDigit()
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension TonightCandidate {
    var route: TitleRoute {
        switch source {
        case .episode(let item): .show(Int(item.track.tvId) ?? 0)
        case .film(let film): .film(Int(film.movieId) ?? 0)
        }
    }

    var posterPath: String? {
        switch source {
        case .episode(let item): item.track.posterPath
        case .film(let film): film.posterPath
        }
    }
}
