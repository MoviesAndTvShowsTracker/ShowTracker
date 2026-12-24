import Foundation

/// The apps your history can come from. The server knows them by the same names.
enum ImportSource: String, Sendable, CaseIterable, Identifiable {
    case letterboxd, trakt, simkl, imdb, tvtime

    var id: Self { self }

    var name: String {
        switch self {
        case .letterboxd: "Letterboxd"
        case .trakt: "Trakt"
        case .simkl: "Simkl"
        case .imdb: "IMDb"
        case .tvtime: "TV Time"
        }
    }

    /// What comes with you, in a few words.
    var brings: String {
        switch self {
        case .letterboxd: "Films, ratings, reviews, watchlist"
        case .trakt, .simkl: "Shows, films, ratings, watchlist"
        case .imdb: "Ratings and watchlist"
        case .tvtime: "A file you saved before it closed"
        }
    }

    /// Where the file is made. TV Time has closed.
    var page: URL? {
        switch self {
        case .letterboxd: URL(string: "https://letterboxd.com/settings/data/")
        case .trakt: URL(string: "https://trakt.tv/settings/data")
        case .simkl: URL(string: "https://simkl.com/apps/backup/")
        case .imdb: URL(string: "https://www.imdb.com/list/ratings")
        case .tvtime: nil
        }
    }

    var steps: [String] {
        switch self {
        case .letterboxd: [
            "On the Letterboxd website, open Settings, then Data.",
            "Choose Export your data. A .zip file downloads.",
            "Come back here and choose that file.",
        ]
        case .trakt: [
            "On the Trakt website, open Settings, then Data.",
            "Ask for an export. It's free, and comes as a .zip file.",
            "Come back here and choose that file.",
        ]
        case .simkl: [
            "On the Simkl website, open Apps, then Export.",
            "Pick the .zip with a .json file inside. Free accounts get one every 30 days.",
            "Come back here and choose that file.",
        ]
        case .imdb: [
            "On the IMDb website, open Your ratings.",
            "Open the menu with three dots and choose Export. Do the same on your watchlist if you keep one.",
            "Come back here and choose the files, both at once if you have two.",
        ]
        case .tvtime: [
            "Find the file you saved. It might be a .zip they emailed you, or .csv or .json files.",
            "Choose it here. If there are several, choose them all at once.",
        ]
        }
    }

    /// The one thing people would otherwise wonder about afterwards.
    var note: String {
        switch self {
        case .letterboxd: "Diary entries keep their days. Films you only marked as watched come in without one. Lists and tags stay behind."
        case .trakt: "Every play keeps its day, and repeats become rewatches. Lists and comments stay behind."
        case .simkl: "Simkl doesn't say when you saw each episode of a finished show, so those come in without a day."
        case .imdb: "IMDb knows when you rated something, not when you watched it, so these come in without a day."
        case .tvtime: "TV Time closed in July 2026, so there's no way to ask for a new file now."
        }
    }
}
