import SwiftUI

/// Best match, then people, then every title.
struct SearchResultsView: View {
    @Environment(\.marqueeTheme) private var theme
    let model: SearchModel
    let onOpen: (MediaItem) -> Void

    var body: some View {
        let store = LibraryStore.shared
        let owned = Set(store.entries.map(\.key))
        let all = model.shown(library: store.entries, owned: owned)
        let top = all.first
        let people = SearchRanker.people(model.results, query: model.words).filter { $0.key != top?.key && $0.profile_path != nil }
        let titles = all.dropFirst().filter { !$0.isPerson }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let top {
                    if model.failed {
                        InlineErrorBanner(message: "Only your library for now. The rest didn't load.") { Task { await model.search() } }
                            .padding(.bottom, 14)
                    }
                    TopResultCard(item: top, owned: owned.contains(top.key), onOpen: onOpen)
                    if !people.isEmpty { PeopleRow(people: people, onOpen: onOpen) }
                    if !titles.isEmpty {
                        ShelfHeader(title: "Titles")
                        PosterGrid(items: titles, caption: { [$0.kind == .tv ? "Series" : "Film", $0.year].compactMap { $0 }.joined(separator: ", ") }, onOpen: onOpen) {
                            Task { await model.loadMore() }
                        }
                    }
                } else if model.failed {
                    ErrorStateView(message: "Check your connection and try again.") { Task { await model.search() } }
                } else if model.searching || model.answered != model.words {
                    VStack(alignment: .leading, spacing: 14) {
                        SkeletonBlock(height: 164, radius: 26)
                        SlowServerLine()
                    }
                    .padding(.horizontal, 20)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Searching")
                } else {
                    EmptyState("Nothing called that. Check the spelling, or try one word.")
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        // New words, new list: a tap never lands on a row from the last one, and it starts at the top.
        .id(model.words)
        .background(theme.ground)
        .scrollDismissesKeyboard(.immediately)
    }
}

/// The closest match, big enough to hit without looking.
struct TopResultCard: View {
    @Environment(\.marqueeTheme) private var theme
    let item: MediaItem
    let owned: Bool
    let onOpen: (MediaItem) -> Void

    var body: some View {
        Group {
            if item.isPerson {
                NavigationLink { PersonView(personId: item.id) } label: { card }.buttonStyle(PressablePosterStyle())
            } else {
                MediaNavLink(id: item.id, kind: item.kind) { card }.posterActions(
                    LibraryEntry(kind: item.kind == .movie ? .movie : .tv, id: item.id, title: item.displayTitle, posterPath: item.poster_path),
                    released: !FilmPageLogic.isUnreleased(item.release_date, today: .now, calendar: .current)
                )
            }
        }
        .simultaneousGesture(TapGesture().onEnded { onOpen(item) })
        .padding(.horizontal, 20)
    }

    private var card: some View {
        HStack(spacing: 18) {
            CachedAsyncImage(url: AppConfig.posterURL(path: item.isPerson ? item.profile_path : item.poster_path), title: item.displayTitle)
                .frame(width: 92, height: 138)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle).houseText(.heading).foregroundStyle(theme.ink).lineLimit(4).multilineTextAlignment(.leading)
                Text(about).houseText(.caption).foregroundStyle(theme.muted)
                if owned {
                    Label("In your library", systemImage: "checkmark")
                        .houseText(.caption)
                        .foregroundStyle(theme.fill)
                        .padding(.top, 6)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(theme.tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var about: String {
        if item.isPerson { return item.role }
        return [item.kind == .tv ? "Series" : "Film", item.year].compactMap { $0 }.joined(separator: ", ")
    }
}

private struct PeopleRow: View {
    @Environment(\.marqueeTheme) private var theme
    let people: [MediaItem]
    let onOpen: (MediaItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShelfHeader(title: "People")
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(people, id: \.key) { person in
                        NavigationLink { PersonView(personId: person.id) } label: {
                            VStack(spacing: 3) {
                                CachedAsyncImage(url: AppConfig.posterURL(path: person.profile_path, size: "w185"), title: person.displayTitle)
                                    .frame(width: 84, height: 84)
                                    .clipShape(Circle())
                                    .padding(.bottom, 5)
                                Text(person.displayTitle).houseText(.caption).foregroundStyle(theme.ink).lineLimit(2).multilineTextAlignment(.center)
                                Text(person.role).houseText(.small).foregroundStyle(theme.muted).lineLimit(1)
                            }
                            .frame(width: 96)
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(PressablePosterStyle())
                        .simultaneousGesture(TapGesture().onEnded { onOpen(person) })
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
    }
}

extension MediaItem {
    /// What a person is known for doing.
    var role: String {
        switch known_for_department {
        case "Directing": "Director"
        case "Writing": "Writer"
        case "Acting", nil: "Actor"
        case let other?: other
        }
    }
}
