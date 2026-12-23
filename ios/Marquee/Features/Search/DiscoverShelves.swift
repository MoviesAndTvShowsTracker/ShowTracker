import SwiftUI

/// One row of Search. Still shapes while it loads; gone, with no gap, if there's nothing to show.
struct DiscoverShelfRow: View {
    @Environment(AppPreferences.self) private var preferences
    let shelf: DiscoverShelf
    let type: LibraryType
    let items: [MediaItem]?
    let failed: Bool

    var body: some View {
        if shelf == .services {
            ServicesShelf(type: type, items: items, failed: failed)
        } else if let items = shown {
            switch shelf {
            case .feature:
                if let item = DiscoverShelf.feature(items) {
                    FeatureCard(item: item)
                } else {
                    nothing
                }
            case .topTen:
                if items.isEmpty { nothing } else { TopTenRow(title: shelf.title(for: type), items: Array(items.prefix(10))) }
            default:
                if items.isEmpty { nothing } else {
                    PosterShelf(title: shelf.title(for: type), items: Array(items.prefix(14)), dated: shelf == .newShows || shelf == .comingThisWeek)
                }
            }
        } else if failed {
            nothing
        } else if shelf == .feature {
            VStack(alignment: .leading, spacing: 10) {
                SkeletonBlock(height: 268, radius: 26).padding(.horizontal, 20)
                SlowServerLine().padding(.horizontal, 20)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ShelfHeader(title: shelf.title(for: type))
                RailSkeleton()
            }
        }
    }

    /// A saved copy of this week may include days that have passed.
    private var shown: [MediaItem]? {
        guard shelf == .comingThisWeek else { return items }
        let today = HomeFeedLogic.key(.now, .current)
        return items?.filter { ($0.release_date ?? $0.first_air_date ?? "") > today }
            .sorted { ($0.release_date ?? $0.first_air_date ?? "") < ($1.release_date ?? $1.first_air_date ?? "") }
    }

    /// Keeps the row's loading alive so a refresh can bring it back.
    private var nothing: some View { Color.clear.frame(height: 0).accessibilityHidden(true) }
}

struct ShelfHeader: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String

    var body: some View {
        Text(title)
            .houseText(.section)
            .foregroundStyle(theme.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 12)
    }
}

private struct FeatureCard: View {
    @Environment(\.marqueeTheme) private var theme
    let item: MediaItem

    var body: some View {
        MediaNavLink(id: item.id, kind: item.kind) {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: 196)
                    .overlay { CachedAsyncImage(url: AppConfig.backdropURL(path: item.backdrop_path)) }
                    .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayTitle).houseText(.heading).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
                    Text("Trending this week").houseText(.caption).foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.tint)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .catalogQuickActions(item, kind: item.kind)
        .padding(.horizontal, 20)
    }
}

private struct TopTenRow: View {
    let title: String
    let items: [MediaItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfHeader(title: title)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .bottom, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        MediaNavLink(id: item.id, kind: item.kind) {
                            HStack(alignment: .bottom, spacing: 0) {
                                RankNumber(rank: index + 1)
                                    .padding(.trailing, -20)
                                    .zIndex(1)
                                CachedAsyncImage(url: AppConfig.posterURL(path: item.poster_path), title: item.displayTitle)
                                    .frame(width: 108, height: 162)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Number \(index + 1), \(item.displayTitle)")
                        }
                        .catalogQuickActions(item, kind: item.kind)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// A seat-coloured numeral that overlaps its poster, cut out with the page colour.
private struct RankNumber: View {
    @Environment(\.marqueeTheme) private var theme
    let rank: Int

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { step in
                let angle = Double(step) / 12 * 2 * .pi
                numeral.foregroundStyle(theme.ground).offset(x: 3 * cos(angle), y: 3 * sin(angle))
            }
            numeral.foregroundStyle(theme.seat)
        }
        .padding(.bottom, -14)
    }

    /// Part of the picture, so it stays one size.
    private var numeral: some View {
        Text("\(rank)").font(.custom("Figtree-ExtraBold", fixedSize: 72)).tracking(-5)
    }
}

struct PosterShelf: View {
    let title: String
    let items: [MediaItem]
    var dated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfHeader(title: title)
            PosterRow(items: items, dated: dated)
        }
    }
}

private struct PosterRow: View {
    @Environment(\.marqueeTheme) private var theme
    @ScaledMetric(relativeTo: .subheadline) private var scaled: CGFloat = 112
    let items: [MediaItem]
    let dated: Bool

    var body: some View {
        let width = min(scaled, 168)
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(items) { item in
                    MediaNavLink(id: item.id, kind: item.kind) {
                        VStack(alignment: .leading, spacing: 0) {
                            CachedAsyncImage(url: AppConfig.posterURL(path: item.poster_path), title: item.displayTitle)
                                .frame(width: width, height: width * 1.5)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .padding(.bottom, 7)
                            Text(item.displayTitle).houseText(.caption).foregroundStyle(theme.ink).lineLimit(1)
                            Text(caption(item)).houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
                        }
                        .frame(width: width, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                    .catalogQuickActions(item, kind: item.kind)
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func caption(_ item: MediaItem) -> String {
        guard dated, let day = (item.release_date ?? item.first_air_date).flatMap({ HomeFeedLogic.day($0, .current) }) else { return item.year ?? "" }
        return day.formatted(.dateTime.day().month(.wide))
    }
}

/// Asks which services you have the first time, right here; "Change" asks again.
private struct ServicesShelf: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppPreferences.self) private var preferences
    let type: LibraryType
    let items: [MediaItem]?
    let failed: Bool
    /// The choice being made; nothing is kept until Done.
    @State private var draft: Set<Int>?

    var body: some View {
        let mine = preferences.preferredProviderIds
        if mine.isEmpty || draft != nil {
            picker(draft ?? mine)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    ShelfHeader(title: DiscoverShelf.services.title(for: type))
                    Spacer()
                    Button("Change") { animate { draft = mine } }
                        .houseText(.row)
                        .foregroundStyle(theme.fill)
                        .frame(minHeight: 44)
                        .padding(.trailing, 20)
                        .accessibilityLabel("Change your services")
                }
                if let items, !items.isEmpty {
                    PosterRow(items: Array(items.prefix(14)), dated: false)
                    Text("Where to watch comes from JustWatch.").houseText(.small).foregroundStyle(theme.muted).padding(.horizontal, 20).padding(.top, 10)
                } else if items != nil || failed {
                    Text(failed ? "Couldn't load these. Pull to try again." : "Nothing here right now.")
                        .houseText(.body).foregroundStyle(theme.muted).padding(.horizontal, 20)
                } else {
                    RailSkeleton()
                }
            }
        }
    }

    private func picker(_ chosen: Set<Int>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("On your services").houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Text("Which ones do you have?").houseText(.body).foregroundStyle(theme.muted)
            }
            ServicePicker(chosen: chosen, back: theme.ground) { draft = $0 }
            HStack(spacing: 10) {
                Button("Done") {
                    animate {
                        preferences.preferredProviderIds = chosen
                        draft = nil
                    }
                }
                .buttonStyle(HousePillStyle())
                .disabled(chosen.isEmpty && preferences.preferredProviderIds.isEmpty)
                if !preferences.preferredProviderIds.isEmpty {
                    Button("Cancel") { animate { draft = nil } }.buttonStyle(HousePillStyle(kind: .soft))
                }
            }
        }
        .padding(18)
        .background(theme.tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.top, 28)
    }

    private func animate(_ change: () -> Void) {
        withAnimation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, change)
    }
}
