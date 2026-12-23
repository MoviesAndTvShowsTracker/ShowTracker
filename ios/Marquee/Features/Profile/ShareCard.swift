import SwiftUI

/// The picture you share: 1080 by 1920, always dark. Never your notes.
struct ShareCard: View {
    let headline: String
    let time: String
    let since: String
    let posters: [UIImage]

    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        let theme = MarqueeTheme.night
        VStack(alignment: .leading, spacing: 0) {
            Text(headline)
                .font(.custom("Figtree-ExtraBold", fixedSize: 40))
                .tracking(-1.4)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .foregroundStyle(theme.ink)
            Spacer(minLength: 0)
            ZStack {
                ForEach(posters.indices, id: \.self) { index in
                    Image(uiImage: posters[index])
                        .resizable()
                        .scaledToFill()
                        .frame(width: 128, height: 192)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(4)
                        .background(theme.ground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .rotationEffect(.degrees((Double(index) - Double(posters.count - 1) / 2) * 14), anchor: UnitPoint(x: 0.5, y: 2.0))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 236, alignment: .top)
            Spacer(minLength: 0)
            Text(time)
                .font(.custom("Figtree-ExtraBold", fixedSize: 58))
                .tracking(-2.4)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(theme.fill)
            Text(since).font(.custom("Figtree-SemiBold", fixedSize: 19)).foregroundStyle(theme.muted)
            HStack(spacing: 14) {
                HouseMark(size: 30, palette: .night)
                Text("Marquee").font(.custom("Figtree-ExtraBold", fixedSize: 20)).foregroundStyle(theme.ink)
            }
            .padding(.top, 30)
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 44)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
        .background(theme.ground)
        .clipped()
    }

    @MainActor
    func picture() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Up to five posters: your most watched shows, then the films you rated highest.
    static func posterPaths(_ page: StatsPage) -> [String] {
        let films = page.films.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }.compactMap(\.poster)
        var seen = Set<String>()
        return Array((page.shows.compactMap(\.tvPosterImage) + films).filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(5))
    }
}

/// See it first, then share it.
struct ShareCardSheet: View {
    @Environment(\.marqueeTheme) private var theme
    let headline: String
    let page: StatsPage
    @State private var picture: UIImage?

    var body: some View {
        VStack(spacing: 20) {
            Group {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFit().transition(.opacity)
                } else {
                    theme.soft.aspectRatio(9 / 16, contentMode: .fit)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview. \(headline). \(StatsPage.time(page.minutes)) \(page.since).")
            if let picture {
                let image = Image(uiImage: picture)
                ShareLink(item: image, preview: SharePreview("My Marquee", image: image)) { Text("Share") }
                    .buttonStyle(HousePillStyle(wide: true))
            } else {
                Button("Share") {}.buttonStyle(HousePillStyle(wide: true)).disabled(true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 34)
        .padding(.bottom, 12)
        .background(theme.ground)
        .presentationDragIndicator(.visible)
        .task {
            var posters: [UIImage] = []
            for path in ShareCard.posterPaths(page) {
                if let url = AppConfig.posterURL(path: path, size: "w500"), let image = await ImageCache.shared.image(for: url) { posters.append(image) }
            }
            let card = ShareCard(headline: headline, time: page.quiet ? "Nothing yet" : StatsPage.time(page.minutes), since: page.since, posters: posters)
            withAnimation(MarqueeMotion.reduced) { picture = card.picture() }
        }
    }
}
