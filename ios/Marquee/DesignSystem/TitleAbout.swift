import SwiftUI

/// The story, where it's on, trailer, scores, people and similar titles, for a show or a film.
struct TitleAbout<Extra: View>: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppPreferences.self) private var preferences
    let id: Int
    let kind: MediaKind
    let name: String
    let overview: String?
    let credits: Credits?
    let similar: [MediaItem]
    @ViewBuilder var extra: () -> Extra

    @State private var providers: [WatchProvider] = []
    @State private var region: String?
    @State private var ratings: MediaRatings?
    @State private var trailer: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let overview, !overview.isEmpty { ReadMore(text: overview, lines: 5) }
            // A show you keep going back to: where is it on? A film you're deciding on: is it any good?
            if kind == .tv {
                where_
                trailerButton
                RatingsStrip(ratings: ratings)
            } else {
                trailerButton
                RatingsStrip(ratings: ratings)
                where_
            }
            people
            extra()
            if !similar.isEmpty {
                PosterShelf(title: "More like this", items: Array(similar.prefix(14))).padding(.horizontal, -20).padding(.top, -28)
            }
        }
        .animation(MarqueeMotion.settle, value: providers.count)
        .task(id: id) {
            async let where_ = WatchProviderService.load(kind: kind, id: id, preferredRegion: preferences.resolvedWatchRegion)
            async let scores = RatingsService.load(kind: kind, id: id)
            async let clip = TMDBService.trailerURL(id: id, kind: kind)
            (providers, region) = await where_
            ratings = await scores
            trailer = await clip
        }
    }

    private var where_: some View { WatchProvidersRow(providers: providers, region: region) }

    @ViewBuilder
    private var trailerButton: some View {
        if let trailer {
            Link(destination: trailer) { Label("Watch the trailer", systemImage: "play.fill") }
                .buttonStyle(HousePillStyle(kind: .soft))
        }
    }

    // MARK: - People

    @ViewBuilder
    private var people: some View {
        let cast = (credits?.cast ?? []).filter { $0.name?.isEmpty == false }.prefix(16)
        let makers = Self.makers(credits, kind: kind)
        if !cast.isEmpty || !makers.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionKicker(text: "Cast and makers")
                if !cast.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            ForEach(Array(cast), id: \.id) { member in
                                NavigationLink { PersonView(personId: member.id) } label: {
                                    CastBubble(name: member.name ?? "", character: member.character, profilePath: member.profile_path, diameter: 84)
                                }
                                .buttonStyle(PressablePosterStyle())
                                .accessibilityIdentifier("castMember")
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.horizontal, -20)
                }
                ForEach(makers, id: \.person.id) { maker in
                    NavigationLink { PersonView(personId: maker.person.id) } label: {
                        HStack {
                            Text(maker.person.name).houseText(.row).foregroundStyle(theme.ink)
                            Spacer()
                            Text(maker.role).houseText(.caption).foregroundStyle(theme.muted)
                            Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).foregroundStyle(theme.muted)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// The people behind it, each once, under the first thing they're credited for.
    static func makers(_ credits: Credits?, kind: MediaKind) -> [(person: CreditPersonRef, role: String)] {
        let crew = credits?.crew ?? []
        let roles: [(Set<String>, String)] = kind == .movie
            ? [(["Director"], "Director"), (["Writer", "Screenplay", "Story"], "Writer")]
            : [(["Creator"], "Creator"), (["Executive Producer"], "Executive producer")]
        var seen = Set<Int>()
        return roles.flatMap { jobs, role in
            CreditPersonRef.unique(crew, jobs: jobs, limit: kind == .movie ? 3 : 2)
                .filter { seen.insert($0.id).inserted }
                .map { ($0, role) }
        }
    }
}

/// A few lines of a story. Tap for the rest.
struct ReadMore: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    let lines: Int
    @State private var open = false

    var body: some View {
        Text(text)
            .houseText(.body)
            .foregroundStyle(theme.ink)
            .lineLimit(open ? nil : lines)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(MarqueeMotion.settle) { open.toggle() } }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(open ? "Shows less" : "Shows it all")
    }
}
