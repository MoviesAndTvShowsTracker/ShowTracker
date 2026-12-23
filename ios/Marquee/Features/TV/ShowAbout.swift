import SwiftUI

/// About a show: its story, where it's on, who's in it and your best episodes.
struct ShowAbout: View {
    let detail: TVDetail
    let log: ShowLog
    let open: (EpisodeRatingsSummary.Entry) -> Void

    var body: some View {
        TitleAbout(
            id: detail.id, kind: .tv, name: detail.displayTitle, overview: detail.overview, credits: detail.credits,
            similar: detail.similar?.results ?? []
        ) {
            let summary = EpisodeRatingsSummary(ratings: log.ratings, names: log.names)
            if summary.hasBest { BestEpisodesCard(entries: summary.best(), onSelect: open) }
        }
    }
}
