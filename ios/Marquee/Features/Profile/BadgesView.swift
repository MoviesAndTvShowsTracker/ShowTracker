import SwiftUI

/// A seat with its number on the back, filled from the bottom as you get closer.
struct BadgeSeat: View {
    @Environment(\.marqueeTheme) private var theme
    let value: String
    let progress: Double

    /// The unlit colour, for a card that isn't the page's own.
    var empty: Color?

    init(value: String, progress: Double, empty: Color? = nil) {
        self.value = value
        self.progress = progress
        self.empty = empty
    }

    var body: some View {
        let done = progress >= 1, empty = empty ?? theme.seatOff
        ZStack(alignment: .top) {
            // The same number twice, so it reads over the lit part and the unlit part.
            back(empty, number: theme.ink)
            back(theme.seat, number: theme.onFill).mask(alignment: .bottom) { Rectangle().frame(height: 62 * progress) }
            Capsule().fill(done ? theme.fill : empty.mix(with: theme.fill, by: 0.35)).frame(width: 76, height: 24).offset(y: 56)
        }
        .frame(width: 80, height: 82, alignment: .top)
        .accessibilityHidden(true)
    }

    private func back(_ color: Color, number: Color) -> some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(color)
            .overlay {
                Text(value).font(.custom("Figtree-ExtraBold", fixedSize: 26)).tracking(-1).foregroundStyle(number).offset(y: -3)
            }
            .frame(width: 68, height: 62)
    }
}

struct BadgesView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    private let badges: [DiaryBadge]
    /// Earned since the last visit: they start dark and light up together.
    @State private var dark: Set<String> = []
    @State private var turns: [String: Double] = [:]
    @State private var opened = false

    init(stats: DashboardStats?) {
        badges = BadgeCatalog.badges(from: stats)
    }

    var body: some View {
        let next = BadgeCatalog.next(badges)
        // Earned first, then whatever is closest.
        let order = badges.enumerated().sorted { ($1.element.progress, $0.offset) < ($0.element.progress, $1.offset) }.map(\.element)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if let next { upNext(next) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: textSize.isAccessibilitySize ? 1 : 3), spacing: 24) {
                    ForEach(order.filter { $0.id != next?.id }) { tile($0) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(theme.ground)
        .navigationTitle("Badges")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(badges.filter(\.earned).count) of \(badges.count)").houseText(.caption).foregroundStyle(theme.muted).fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .task {
            guard !opened else { return }
            opened = true
            let new = BadgeCatalog.takeNew(badges)
            guard !new.isEmpty else { return }
            dark = new
            try? await Task.sleep(for: .milliseconds(450))
            Haptics.thud()
            withAnimation(reduceMotion ? MarqueeMotion.reduced : .spring(response: 0.6, dampingFraction: 0.8)) { dark = [] }
        }
    }

    private func upNext(_ badge: DiaryBadge) -> some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))
        return layout {
            BadgeSeat(value: badge.mark, progress: badge.progress, empty: theme.ground)
            VStack(alignment: .leading, spacing: 3) {
                Text(badge.title).houseText(.section).foregroundStyle(theme.ink)
                Text(badge.left).houseText(.caption).foregroundStyle(theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(theme.tint, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ badge: DiaryBadge) -> some View {
        Button {
            Haptics.tick()
            if !reduceMotion { withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { turns[badge.id, default: 0] += 360 } }
        } label: {
            VStack(spacing: 2) {
                BadgeSeat(value: badge.mark, progress: dark.contains(badge.id) ? 0 : badge.progress)
                    .rotation3DEffect(.degrees(turns[badge.id, default: 0]), axis: (0, 1, 0), perspective: 0.4)
                    .padding(.bottom, 6)
                Text(badge.title).houseText(.caption).fontWeight(.semibold).foregroundStyle(theme.ink)
                Text(badge.detail).houseText(.small).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.title). \(badge.detail). \(badge.earned ? "Earned" : badge.left)")
    }
}
