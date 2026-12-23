import Foundation

/// What a shared picture says, before it's drawn. Never your notes.
struct SharePicture: Identifiable {
    struct Seat: Equatable {
        let you: Bool
        let them: Bool
    }

    enum Scene {
        /// Five seats, each lit from 0 to 1.
        case rating([Double])
        case episodes([Seat])
        case nights(HouseNights, StatsRangeKey)
        /// Up to five poster paths, the first in the middle.
        case posters([String])
    }

    let id = UUID()
    let title: String
    let line: String
    /// One large number, like "94 hours".
    var big: String?
    let scene: Scene
    /// What's on the screen.
    var art: TitleRoute?
    var posterPath: String?
    /// Who you share this show with, and what the line says when they're in the picture.
    var partner: String?
    var pairLine: String?

    var link: URL? {
        switch art {
        case .film(let id): URL(string: "https://www.themoviedb.org/movie/\(id)")
        case .show(let id): URL(string: "https://www.themoviedb.org/tv/\(id)")
        case nil: nil
        }
    }

    /// Whether "with Sam" is true: they've seen everything you have.
    var sawItTogether: Bool {
        guard partner != nil, case .episodes(let seats) = scene else { return false }
        return seats.contains(where: \.you) && seats.allSatisfy { $0.them || !$0.you }
    }

    func words(together: Bool) -> String { together ? pairLine ?? line : line }

    // MARK: - Kinds

    static func film(id: Int, title: String, facts: String, posterPath: String?, count: Int, stars: Double?, date: Date?, today: Date = .now) -> SharePicture {
        let lit: [Double] = if let stars, stars > 0 { (0..<5).map { min(1, max(0, stars - Double($0))) } }
            // Not rated: one seat, yours.
            else { count > 0 ? [0, 0, 1, 0, 0] : [0, 0, 0, 0, 0] }
        let day = date.map { date in
            let words = Date.FormatStyle.house.day().month(.wide)
            return date.formatted(Calendar.house.isDate(date, equalTo: today, toGranularity: .year) ? words : words.year())
        }
        return SharePicture(title: title, line: count > 0 ? day.map { "Watched on \($0)" } ?? facts : facts, scene: .rating(lit), art: .film(id), posterPath: posterPath)
    }

    /// `episodes` and `watched` are "season-episode" keys. `with` is who you share the show with, and what they've seen.
    static func season(showId: Int, title: String, number: Int, episodes: [String], watched: Set<String>, posterPath: String?, with: (name: String, seen: Set<String>)? = nil) -> SharePicture {
        let name = number == 0 ? "Specials" : "Season \(number)", seen = episodes.count { watched.contains($0) }
        let line = seen == 0 ? name : seen < episodes.count ? "\(name), \(seen) of \(episodes.count) episodes"
            : episodes.count == 1 ? "\(name), 1 episode" : "\(name), all \(seen) episodes"
        return SharePicture(
            title: title, line: line,
            scene: .episodes(episodes.map { Seat(you: watched.contains($0), them: with?.seen.contains($0) ?? false) }),
            art: .show(showId), posterPath: posterPath, partner: with?.name, pairLine: with.map { "\(name) with \($0.name)" }
        )
    }

    static func stats(_ page: StatsPage, _ house: HouseNights?) -> SharePicture {
        let today = house?.today ?? .now
        let title = switch page.key {
        case .week: "My week"
        case .month: "My \(today.formatted(.house.month(.wide)))"
        case .year: "My \(String(Calendar.house.component(.year, from: today)))"
        case .all: "My watching"
        }
        let nights = page.key == .all ? 0 : house?.nights(in: page.key).count { $0.minutes > 0 } ?? 0
        return SharePicture(
            title: title, line: nights > 0 ? "over \(nights) \(nights == 1 ? "night" : "nights")" : page.since,
            big: page.quiet ? "Nothing yet" : StatsPage.time(page.minutes),
            // An older server sends no nights.
            scene: house.map { .nights($0, page.key) } ?? .posters(page.shows.compactMap(\.tvPosterImage).filter { !$0.isEmpty })
        )
    }

    /// Your newest hearts, or your best rated when you haven't given any. Nil with no posters to show.
    static func favourites(_ entries: [LibraryEntry]) -> SharePicture? {
        let (loved, best) = ProfileModel.favourites(entries), five = (loved.isEmpty ? best : loved).prefix(5)
        guard !five.isEmpty else { return nil }
        let seen = LibraryQuery.counts(entries)[.watched, default: 0]
        return SharePicture(
            title: loved.isEmpty ? "My top rated" : "My favourites",
            line: seen > five.count ? "Out of \(seen.formatted()) films and shows" : "Films and shows I love",
            scene: .posters(five.compactMap(\.posterPath))
        )
    }
}

/// Where the seats go under the screen, on a 360 by 640 picture.
enum ShareSeats {
    struct Place {
        let box: CGRect
        let row: Int
        /// Degrees. The ends turn towards the screen.
        let turn: Double
    }

    static let room = CGRect(x: 22, y: 340, width: 316, height: 146)
    private static let bend = 11.0

    /// Evenly filled rows, as large as fit. One more row has to earn it with clearly bigger seats.
    static func place(_ count: Int) -> [Place] {
        guard count > 0 else { return [] }
        // A few seats leave space for the empty rows in front of them.
        let height = (count <= 60 ? 118 : room.height) - bend
        var rows = 1, width = 0.0
        for n in 1...min(count, 40) {
            let across = Double((count + n - 1) / n)
            let fits = min(54, room.width / (across * 1.2), height / Double(n) * SeatShape.aspect * 0.88)
            if fits > width * 1.12 { (rows, width) = (n, fits) }
        }
        let tall = width / SeatShape.aspect, step = min(tall / 0.88, height / Double(rows))
        var places: [Place] = []
        for row in 0..<rows {
            // The longer rows are at the back.
            let across = count / rows + (row >= rows - count % rows ? 1 : 0), middle = room.maxY - tall / 2 - Double(rows - 1 - row) * step
            let apart = min(width * 1.36, room.width / Double(across))
            for seat in 0..<across {
                let away = Double(seat) - Double(across - 1) / 2, u = across > 1 ? away / (Double(across - 1) / 2) : 0
                let x = room.midX + away * apart, y = middle - bend * u * u * min(1, Double(across) / 5)
                places.append(Place(box: CGRect(x: x - width / 2, y: y - tall / 2, width: width, height: tall), row: row, turn: -u * 5))
            }
        }
        return places
    }

    /// The top of the first row, which is where empty ones can go above.
    static func top(_ places: [Place]) -> Double { places.map { Double($0.box.minY) }.min() ?? Double(room.maxY) }
}
