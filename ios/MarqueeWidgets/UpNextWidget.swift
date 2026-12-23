import SwiftUI
import WidgetKit

struct UpNextWidget: Widget {
    var body: some WidgetConfiguration {
        // The name people's Home Screens already know it by.
        StaticConfiguration(kind: "ContinueWatchingWidget", provider: SnapshotProvider()) { entry in
            UpNextFace(entry: entry).houseWidget(url: entry.snapshot?.upNext?.url ?? WidgetSnapshot.homeURL)
        }
        .configurationDisplayName("Up next")
        .description("The episode you're on.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct UpNextFace: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.marqueeTheme) private var theme
    let entry: SnapshotEntry

    private var show: WidgetSnapshot.UpNext? { entry.snapshot?.upNext }
    private var title: String { show?.title ?? (entry.snapshot == nil ? "Your diary" : "Nothing waiting") }
    private var line: String { show?.line ?? (entry.snapshot == nil ? "Open Marquee to start" : "Find something new") }

    var body: some View {
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 0) {
                WidgetPicture(data: entry.picture)
                words.padding(.horizontal, 14).padding(.top, 9).padding(.bottom, 13)
            }
            .accessibilityElement(children: .combine)
        } else {
            GeometryReader { box in
                HStack(spacing: 0) {
                    WidgetPicture(data: entry.picture).frame(width: box.size.width * 0.46)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next").houseText(.small).foregroundStyle(theme.muted)
                        Spacer(minLength: 6)
                        words
                    }
                    .padding(16)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .houseText(family == .systemSmall ? .row : .heading)
                .foregroundStyle(theme.ink)
                .lineLimit(family == .systemSmall ? 1 : 2)
                .minimumScaleFactor(0.85)
            Text(line)
                .houseText(.small)
                .foregroundStyle(theme.muted)
                .lineLimit(family == .systemSmall ? 1 : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The show's picture, or our seats until there is one.
private struct WidgetPicture: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.widgetRenderingMode) private var mode
    let data: Data?

    var body: some View {
        Color.clear
            .overlay {
                if let picture = data.flatMap(UIImage.init(data:)) {
                    Image(uiImage: picture).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                } else {
                    ZStack {
                        mode == .fullColor ? theme.tint : Color.white.opacity(0.12)
                        HouseMark(size: 54)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
