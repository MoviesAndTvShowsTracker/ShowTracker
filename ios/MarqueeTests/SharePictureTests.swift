import XCTest
@testable import Marquee

@MainActor
final class SharePictureTests: XCTestCase {
    private func day(_ key: String) -> Date { HouseNightsTests.date(key) }

    private func film(stars: Double? = nil, count: Int = 1, date: Date? = nil) -> SharePicture {
        .film(id: 1, title: "Perfect Days", facts: "2023, 2 h 4 min", posterPath: nil, count: count, stars: stars, date: date, today: day("2026-12-23"))
    }

    private func row(_ picture: SharePicture) -> [Double] {
        if case .rating(let seats) = picture.scene { seats } else { [] }
    }

    // MARK: Films

    func testSeatsAreYourRating() {
        XCTAssertEqual(row(film(stars: 5)), [1, 1, 1, 1, 1])
        XCTAssertEqual(row(film(stars: 3.5)), [1, 1, 1, 0.5, 0])
        XCTAssertEqual(row(film()), [0, 0, 1, 0, 0], "watched, not rated: one seat, yours")
        XCTAssertEqual(row(film(count: 0)), [0, 0, 0, 0, 0])
    }

    func testFilmWords() {
        XCTAssertEqual(film(date: day("2026-12-21")).line, "Watched on \(day("2026-12-21").formatted(.house.day().month(.wide)))")
        XCTAssertTrue(film(date: day("2024-02-03")).line.contains("2024"), "an old one says which year")
        XCTAssertEqual(film().line, "2023, 2 h 4 min", "no day known")
        XCTAssertEqual(film(count: 0, date: nil).line, "2023, 2 h 4 min")
    }

    // MARK: Seasons

    private func season(_ number: Int = 2, count: Int = 4, mine: Int, theirs: Int? = nil) -> SharePicture {
        let keys = (1...count).map { "\(number)-\($0)" }
        return .season(showId: 9, title: "Severance", number: number, episodes: keys, watched: Set(keys.prefix(mine)), posterPath: nil,
                       with: theirs.map { ("Sam", Set(keys.prefix($0))) })
    }

    func testASeatForEachEpisode() {
        guard case .episodes(let seats) = season(mine: 3, theirs: 4).scene else { return XCTFail() }
        XCTAssertEqual(seats.map(\.you), [true, true, true, false])
        XCTAssertEqual(seats.map(\.them), [true, true, true, true])
        XCTAssertEqual(season(mine: 3, theirs: 4).partner, "Sam")
        XCTAssertNil(season(mine: 3).partner)
    }

    func testItOnlySaysTogetherWhenItsTrue() {
        XCTAssertTrue(season(mine: 4, theirs: 4).sawItTogether)
        XCTAssertTrue(season(mine: 3, theirs: 4).sawItTogether)
        XCTAssertFalse(season(mine: 4, theirs: 2).sawItTogether)
        XCTAssertFalse(season(mine: 0, theirs: 2).sawItTogether)
        XCTAssertFalse(season(mine: 4).sawItTogether)
    }

    func testSeasonWords() {
        XCTAssertEqual(season(mine: 4).line, "Season 2, all 4 episodes")
        XCTAssertEqual(season(mine: 3).line, "Season 2, 3 of 4 episodes")
        XCTAssertEqual(season(mine: 0).line, "Season 2")
        XCTAssertEqual(season(count: 1, mine: 1).line, "Season 2, 1 episode")
        XCTAssertEqual(season(0, mine: 4).line, "Specials, all 4 episodes")
        XCTAssertEqual(season(mine: 4, theirs: 4).words(together: true), "Season 2 with Sam")
        XCTAssertEqual(season(mine: 4, theirs: 4).words(together: false), "Season 2, all 4 episodes")
    }

    func testSeatsAlwaysFit() {
        for count in [1, 2, 5, 6, 8, 10, 13, 24, 62, 200, 1200] {
            let seats = ShareSeats.place(count)
            XCTAssertEqual(seats.count, count)
            for seat in seats {
                XCTAssertTrue(ShareSeats.room.insetBy(dx: -0.5, dy: -0.5).contains(seat.box), "\(count): \(seat.box)")
                XCTAssertGreaterThan(seat.box.width, 2)
            }
            for (a, b) in zip(seats, seats.dropFirst()) where count <= 200 { XCTAssertFalse(a.box.insetBy(dx: 0.2, dy: 0.2).intersects(b.box.insetBy(dx: 0.2, dy: 0.2)), "\(count) overlap") }
        }
        XCTAssertEqual(Set(ShareSeats.place(5).map(\.row)).count, 1, "a rating is one row")
        XCTAssertEqual(Set(ShareSeats.place(10).map(\.row)).count, 2)
    }

    // MARK: Favourites

    private func entry(_ id: Int, poster: String?, lists: Set<LibraryList> = [.favourites]) -> LibraryEntry {
        LibraryEntry(kind: .movie, id: String(id), title: "Film \(id)", posterPath: poster, year: nil, rating: nil, lists: lists, activityAt: nil, watched: 1, aired: nil)
    }

    func testFavourites() {
        let seven = (1...7).map { entry($0, poster: $0 == 1 ? nil : "/\($0).jpg") }
        guard let picture = SharePicture.favourites(seven), case .posters(let paths) = picture.scene else { return XCTFail() }
        XCTAssertEqual(paths.count, 5)
        XCTAssertFalse(paths.contains(""))
        XCTAssertEqual(picture.title, "My favourites")
        XCTAssertNil(SharePicture.favourites([entry(1, poster: nil)]))
        XCTAssertNil(SharePicture.favourites([]))
    }

    // MARK: The picture itself

    func testEveryPictureDrawsAtStorySize() throws {
        let house = try XCTUnwrap(HouseNights(HouseNightsTests.house(today: "2026-12-23", logged: ["2026-03-01": 120, "2026-12-22": 60], months: ("2025-01", Array(repeating: 90, count: 24)))))
        let nights = StatsRangeKey.allCases.map { SharePicture(title: "My year", line: "over 2 nights", big: "3 hours", scene: .nights(house, $0)) }
        for picture in [film(stars: 4.5), season(count: 62, mine: 30, theirs: 40), SharePicture(title: "A", line: "B", scene: .posters(["/a.jpg"]))] + nights {
            for look in ShareLook.allCases {
                let view = SharePictureView(picture: picture, look: look)
                let image = try XCTUnwrap(view.image()?.cgImage)
                XCTAssertEqual([image.width, image.height], [1080, 1920])
                XCTAssertNotNil(view.png())
            }
        }
    }

    private func alpha(_ image: UIImage?) throws -> UInt8 {
        let picture = try XCTUnwrap(image?.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(picture, in: CGRect(x: 0, y: 1 - picture.height, width: picture.width, height: picture.height))
        return pixel[3]
    }

    func testAStickerIsSeeThroughAndTheRestAreNot() throws {
        XCTAssertEqual(try alpha(SharePictureView(picture: film(stars: 5), look: .photo).image()), 0)
        XCTAssertEqual(try alpha(SharePictureView(picture: film(stars: 5), look: .night).image()), 255)
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { UIColor.white.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 40, height: 30)) }
        XCTAssertEqual(try alpha(SharePictureView(picture: film(stars: 5), look: .photo, photo: photo).image()), 255)
        let sticker = try XCTUnwrap(SharePictureView(picture: film(stars: 5), look: .photo).sticker()?.cgImage)
        XCTAssertLessThan(sticker.height, 1000, "no empty space above the seats")
    }
}
