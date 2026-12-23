import SwiftUI

/// Shows you share that aren't on offer tonight, and who has to catch up.
struct SharedShows: View {
    @Environment(\.marqueeTheme) private var theme
    let shows: [PairShow]
    /// Where you are, as Home knows it. It can be newer than the server's.
    let items: [UpNextItem]
    let name: String

    var body: some View {
        let rows = shows.map { show in (show: show, standing: mine(show).standing) }
        VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                HomeHeading(title: rows.allSatisfy { $0.standing.isApart } ? "Not in step yet" : "Also together")
                ForEach(rows, id: \.show.id) { row in
                    NavigationLink(value: row.show.route) {
                        HStack(spacing: 12) {
                            TitleLine(title: row.show.route, name: row.show.title, posterPath: row.show.poster, detail: PairWords.finding(row.standing, name))
                            SeatPair(you: row.standing.youLit, them: row.standing.theyLit, width: 17)
                        }
                    }
                    .buttonStyle(PressablePosterStyle())
                }
                .padding(.horizontal, 20)
            } else if PairStore.shared.shared.isEmpty {
                NavigationLink { PairView() } label: { Text("Choose shows to share") }
                    .buttonStyle(HousePillStyle(kind: .soft, wide: true))
                    .padding(.horizontal, 20)
            }
        }
    }

    private func mine(_ show: PairShow) -> PairShow {
        guard let track = items.first(where: { $0.id == show.tvId })?.track, var place = show.mine, !place.rewatching else { return show }
        place.next = track.showProgress.next
        if let season = track.lastSeason, let episode = track.lastEpisode { place.seen.append("\(season)-\(episode)") }
        return show.seen(from: place)
    }
}

private extension Standing {
    /// One of you has some catching up to do.
    var isApart: Bool {
        switch self {
        case .ahead, .behind, .apart: true
        case .step, .done: false
        }
    }

    /// Whoever is ahead has their seat lit.
    var youLit: Bool {
        switch self {
        case .behind, .step, .done: true
        case .ahead: false
        case .apart(let them): them
        }
    }

    var theyLit: Bool {
        switch self {
        case .ahead, .step, .done: true
        case .behind: false
        case .apart(let them): !them
        }
    }
}
