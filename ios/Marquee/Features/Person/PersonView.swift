import SwiftUI

/// Someone who makes films and shows, and how much of their work you've seen.
struct PersonView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let personId: Int

    @State private var person: PersonDetail?
    @State private var error: String?
    @State private var work: PersonCreditsProcessor.Work?
    @State private var showing = Self.page
    private static let page = 30

    private var store: LibraryStore { .shared }

    var body: some View {
        PicturePage(title: person?.displayName ?? " ", height: 372, refresh: load) {
            CachedAsyncImage(url: AppConfig.posterURL(path: person?.profile_path, size: "h632"))
                .frame(maxHeight: .infinity, alignment: .top)
        } content: {
            if let person {
                about(person)
                if let work, !work.credits.isEmpty { filmography(work) }
            } else if let error {
                ErrorStateView(message: error) { Task { await load() } }.padding(.horizontal, -20)
            } else {
                skeleton
            }
        }
        .accessibilityIdentifier("personView")
        .task { await load() }
        // What you've seen can change while this page is open underneath a film.
        .onChange(of: store.filmPlays.count) { sort() }
        .onChange(of: store.showsSeen) { sort() }
    }

    // MARK: - Parts

    @ViewBuilder
    private func about(_ person: PersonDetail) -> some View {
        Text(person.displayName)
            .houseText(.title)
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        let line = PersonCreditsProcessor.about(role: person.roleLabel, born: person.birthday, died: person.deathday, place: person.place_of_birth)
        if !line.isEmpty {
            Text(line).houseText(.body).foregroundStyle(theme.muted).padding(.top, 2)
        }
        if let work, store.isLoaded, work.total > 0 { count(work).padding(.top, 16) }
        if let story = person.biography?.trimmingCharacters(in: .whitespacesAndNewlines), !story.isEmpty {
            ReadMore(text: story, lines: 3).padding(.top, 16)
        }
    }

    private func count(_ work: PersonCreditsProcessor.Work) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Text("\(work.seen) of \(work.total)")
                .houseText(.heading)
                .monospacedDigit()
                .contentTransition(.numericText())
                .fixedSize()
            Text(PersonCreditsProcessor.line(seen: work.seen, total: work.total)).houseText(.caption)
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(theme.tint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PersonCreditsProcessor.line(seen: work.seen, total: work.total))
    }

    private func filmography(_ work: PersonCreditsProcessor.Work) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : 3)
        return VStack(spacing: 20) {
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(work.credits.prefix(showing), id: \.stableId) { credit in
                    MediaNavLink(id: credit.id, kind: credit.kind) { CreditTile(credit: credit) }
                        .posterActions(
                            LibraryEntry(kind: credit.kind == .movie ? .movie : .tv, id: credit.id, title: credit.displayTitle, posterPath: credit.poster_path),
                            released: !FilmPageLogic.isUnreleased(credit.release_date, today: .now, calendar: .current)
                        )
                }
            }
            if work.credits.count > showing {
                Button("Show \(min(60, work.credits.count - showing)) more") { showing += 60 }
                    .buttonStyle(HousePillStyle(kind: .soft))
            }
        }
        .padding(.top, 20)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 14) {
            SkeletonBlock(height: 32, width: 210, radius: 8)
            SkeletonBlock(height: 16, width: 260, radius: 6)
            SkeletonBlock(height: 60, radius: 24)
            HStack(spacing: 12) { ForEach(0..<3, id: \.self) { _ in SkeletonBlock(height: 172, radius: 12) } }
            SlowServerLine()
        }
    }

    // MARK: - Loading

    private func load() async {
        async let diary: Void = store.refresh()
        do {
            person = try await TMDBService.person(id: personId)
            error = nil
        } catch {
            if person == nil, !Task.isCancelled { self.error = error.localizedDescription }
        }
        await diary
        sort()
    }

    private func sort() {
        guard let person else { return }
        work = PersonCreditsProcessor.work(
            cast: person.combined_credits?.cast ?? [], crew: person.combined_credits?.crew ?? [], department: person.known_for_department,
            films: Set(store.filmPlays.keys), shows: store.showsSeen, today: Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        )
    }
}

private struct CreditTile: View {
    @Environment(\.marqueeTheme) private var theme
    let credit: PersonCredit

    private var role: String? {
        let role = credit.character?.isEmpty == false ? credit.character : credit.job
        return role?.replacingOccurrences(of: " (voice)", with: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Color.clear
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay { CachedAsyncImage(url: AppConfig.posterURL(path: credit.poster_path), title: credit.displayTitle) }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .seenSeat(credit.id, kind: credit.kind)
                .padding(.bottom, 5)
            Text(credit.displayTitle).houseText(.caption).fontWeight(.semibold).foregroundStyle(theme.ink).lineLimit(2)
            Text(role ?? credit.year ?? " ").houseText(.small).fontWeight(.regular).foregroundStyle(theme.muted).lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }
}
