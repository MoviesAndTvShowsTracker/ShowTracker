import SwiftUI
import WidgetKit

struct SnapshotEntry: TimelineEntry {
    let date: Date
    /// Nil until someone signs in.
    let snapshot: WidgetSnapshot?
    var picture: Data? = nil
}

/// What the app last left, drawn again each midnight. The app asks for a redraw when something changes.
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        let now = entry(.now)
        completion(now.snapshot == nil && context.isPreview ? SnapshotEntry(date: .now, snapshot: .sample) : now)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let first = entry(.now)
        let today = Calendar.current.startOfDay(for: .now)
        let midnights = (1...7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        let later = midnights.map { SnapshotEntry(date: $0, snapshot: first.snapshot, picture: first.picture) }
        completion(Timeline(entries: [first] + later, policy: .atEnd))
    }

    private func entry(_ date: Date) -> SnapshotEntry {
        let store = WidgetSnapshotStore.shared
        let snapshot = store.load()
        return SnapshotEntry(date: date, snapshot: snapshot, picture: snapshot?.upNext.flatMap { store.picture(for: $0.tvId) })
    }
}

private extension WidgetSnapshot {
    /// For the widget gallery, before there's a diary to show.
    static var sample: WidgetSnapshot {
        WidgetSnapshot(upNext: UpNext(tvId: 1, title: "Your next episode", line: "S1 E1"), week: [],
                       watched: Watched(minutes: 282, films: 1, episodes: 5), streak: 5, updatedAt: .now)
    }
}

/// House colours behind a widget. iOS takes this away when someone tints their Home Screen.
struct WidgetGround: View {
    @Environment(\.colorScheme) private var scheme
    var tinted = false

    var body: some View {
        let theme = MarqueeTheme.resolve(colorScheme: scheme)
        tinted ? theme.tint : theme.ground
    }
}

/// Shapes that are solid colour in the House, and shades of glass on a tinted Home Screen.
struct WidgetSeat: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.marqueeTheme) private var theme
    let lit: Bool
    /// On the highlighted card, where an unlit seat would sink into the ground.
    var onTint = false
    /// Something is written on it, so on glass it can't be solid.
    var written = false

    var body: some View {
        SeatShape()
            .fill(mode == .fullColor ? (lit ? theme.seat : onTint ? theme.ink.opacity(0.14) : theme.seatOff) : .white.opacity(written ? (lit ? 0.42 : 0.1) : lit ? 1 : 0.25))
            .aspectRatio(SeatShape.aspect, contentMode: .fit)
            .widgetAccentable(lit)
    }
}

extension View {
    func houseWidget(url: URL, tinted: Bool = false) -> some View {
        marqueeTheme()
            // Widgets can't grow, so the words stop before they'd be cut off.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .widgetURL(url)
            .containerBackground(for: .widget) { WidgetGround(tinted: tinted) }
    }
}
