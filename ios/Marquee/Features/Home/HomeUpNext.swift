import SwiftUI

/// A section's name on Home, with room for one link.
struct HomeHeading<Trailing: View>: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .houseText(.heading)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            trailing().houseText(.row).foregroundStyle(theme.fill)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }
}

extension HomeHeading where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

/// Three shows you can log with one tap. The rest are a tap away.
struct UpNextSection: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    let model: UpNextModel
    let today: Date

    /// Ones you can watch now come first; if nothing is out, the ones you're waiting for.
    private var rows: [UpNextItem] {
        let ready = model.items.filter { HomeFeedLogic.trailing(for: $0, today: today) == .mark }
        return Array((ready.isEmpty ? model.items : ready).prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeHeading(title: "Up next") {
                if model.items.count > rows.count {
                    NavigationLink("All \(model.items.count)", value: HomeRoute.upNext)
                }
            }
            if model.items.isEmpty {
                EmptyState("Nothing on the go.", button: "Find a show") { router.open(.search) }
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { UpNextRow(item: $0, model: model, today: today, wide: true) }
                }
                .padding(.horizontal, 20)
                .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: rows.map(\.id))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-upnext")
    }
}

/// One show: its next episode, and the check that logs it.
struct UpNextRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let item: UpNextItem
    let model: UpNextModel
    let today: Date
    /// Home shows a wide picture and the length; the full list shows the poster and how far in you are.
    let wide: Bool

    private var name: String { item.track.tvTitle ?? "Show" }
    private var route: TitleRoute { .show(Int(item.track.tvId) ?? 0) }

    var body: some View {
        let progress = item.track.showProgress
        HStack(spacing: 12) {
            NavigationLink(value: route) {
                if wide {
                    TitleLine(title: route, name: name, posterPath: item.track.posterPath, detail: detail(progress))
                } else {
                    posterRow(progress)
                }
            }
            .buttonStyle(PressablePosterStyle())
            trailing(progress)
        }
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .leading)))
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: progress.watched)
    }

    private func detail(_ progress: ShowProgress) -> String {
        guard let next = progress.next else { return "All caught up" }
        let code = "S\(next.season) E\(next.episode)"
        if wide { return item.minutes.map { "\(code), \($0) min" } ?? next.line }
        let left = progress.total - progress.watched
        return left > 0 ? "\(code), \(left) left" : code
    }

    private func posterRow(_ progress: ShowProgress) -> some View {
        HStack(spacing: 14) {
            CachedAsyncImage(url: AppConfig.posterURL(path: item.track.posterPath, size: "w154"), title: String(name.prefix(1)))
                .frame(width: 44, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).houseText(.row).foregroundStyle(theme.ink)
                Text(detail(progress))
                    .houseText(.caption)
                    .foregroundStyle(theme.muted)
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .opacity : .numericText())
                if progress.total > 0 {
                    ProgressBar(share: progress.fraction).frame(maxWidth: 190).padding(.top, 4)
                }
            }
            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func trailing(_ progress: ShowProgress) -> some View {
        switch HomeFeedLogic.trailing(for: item, today: today) {
        case .mark:
            LogCheck(
                done: model.justMarked.contains(item.id),
                label: "Mark \(name) season \(progress.next?.season ?? 0) episode \(progress.next?.episode ?? 0) watched"
            ) { Task { await model.mark(item) } }
        case .airs(let when):
            Text(when)
                .houseText(.caption)
                .foregroundStyle(theme.muted)
                .accessibilityLabel("Airs \(when)")
        case .chevron:
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.muted)
                .frame(width: 44)
                .accessibilityHidden(true)
        }
    }
}

/// How far in you are.
struct ProgressBar: View {
    @Environment(\.marqueeTheme) private var theme
    let share: Double

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(theme.seatOff)
                .overlay(alignment: .leading) {
                    Capsule().fill(theme.seat).frame(width: max(6, geo.size.width * min(1, max(0, share))))
                }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
