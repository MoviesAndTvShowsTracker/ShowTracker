import CoreGraphics
import Foundation

/// Where every seat goes for one question about your nights. The list never changes order, so each seat can travel.
struct SeatPlan {
    struct Frame: Equatable {
        /// The middle of the seat.
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var alpha: Double

        var rect: CGRect { CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height) }

        func mix(_ other: Frame, _ t: Double) -> Frame {
            Frame(x: x + (other.x - x) * t, y: y + (other.y - y) * t, width: width + (other.width - width) * t,
                  height: height + (other.height - height) * t, alpha: alpha + (other.alpha - alpha) * t)
        }
    }

    struct Label: Equatable {
        let text: String
        let x: Double
        let y: Double
    }

    /// Every night, then every month.
    private(set) var frames: [Frame]
    private(set) var labels: [Label] = []

    private static let shape = 1.16

    init(_ house: HouseNights, _ range: StatsRangeKey, _ order: SeatOrder, _ size: CGSize) {
        let nights = house.nights, months = house.months
        let gone = Frame(x: size.width / 2, y: size.height / 2, width: 2, height: 2, alpha: 0)
        frames = Array(repeating: gone, count: nights.count + months.count)
        guard size.width > 40, size.height > 40 else { return }
        let w = size.width, h = size.height

        if range == .all {
            allTime(months, offset: nights.count, w, h)
            // This year's nights fold into their months.
            let year = months.last?.year
            for index in nights.indices {
                let c = nights[index].key.split(separator: "-").compactMap { Int($0) }
                if c[0] == year { frames[index] = frames[nights.count + months.count - 12 + c[1] - 1]; frames[index].alpha = 0 }
            }
            return
        }
        let used = nights.indices.filter { house.includes(nights[$0], in: range) }
        let real = used.filter { nights[$0].minutes > 0 && nights[$0].minutes <= HouseNights.longestNight }.sorted { nights[$0].minutes > nights[$1].minutes }
        switch (range, order) {
        case (.week, _): week(used, house, w, h)
        case (_, .weekdays): weekdays(used.filter { nights[$0].minutes > 0 }.sorted { nights[$0].minutes > nights[$1].minutes }, house, w, h)
        case (_, .longest): longest(real, nights, w, h)
        case (.month, _): month(used, house, w, h)
        default: year(used, nights, w, h)
        }
    }

    /// The lit seat nearest a point, within a finger's width.
    func seat(at point: CGPoint, _ house: HouseNights) -> Int? {
        var best: Int?, closest = 26.0
        for (index, frame) in frames.enumerated() where frame.alpha > 0.5 {
            let minutes = index < house.nights.count ? house.nights[index].minutes : house.months[index - house.nights.count].minutes
            guard minutes > 0 else { continue }
            let away = hypot(max(0, abs(frame.x - point.x) - frame.width / 2), max(0, abs(frame.y - point.y) - frame.height / 2))
            if away < closest { (closest, best) = (away, index) }
        }
        return best
    }

    // MARK: - Arrangements

    /// Twelve curved rows, January nearest the screen.
    private mutating func year(_ used: [Int], _ nights: [HouseNights.Night], _ w: Double, _ h: Double) {
        let top = 22.0, row = (h - top - 4) / 12
        for index in used {
            let c = nights[index].key.split(separator: "-").compactMap { Int($0) }
            let m = Double(c[1] - 1), scale = 0.86 + 0.14 * m / 11, u = Double(c[2] - 16) / 15, half = w / 2 - 22
            let step = half / 15 * scale
            frames[index] = Frame(x: w / 2 + 8 + u * half * scale, y: top + row * (m + 0.5) - 14 * u * u, width: min(step - 2, 16),
                                  height: min(row - 5, 15) * scale, alpha: 1)
            if c[2] == 1 {
                let name = Calendar.house.veryShortStandaloneMonthSymbols[c[1] - 1]
                labels.append(Label(text: name, x: w / 2 + 8 - half * scale - step / 2 - 9, y: top + row * (m + 0.5) - 14))
            }
        }
    }

    private mutating func month(_ used: [Int], _ house: HouseNights, _ w: Double, _ h: Double) {
        guard let first = used.first else { return }
        let lead = house.weekday(house.nights[first]), rows = ((used.count + lead) + 6) / 7
        let column = (w - 32) / 7, row = (h - 36) / Double(rows)
        let width = min(column - 8, (row - 6) / Self.shape)
        for (place, index) in used.enumerated() {
            let c = (place + lead) % 7, u = Double(c - 3) / 3
            frames[index] = Frame(x: 16 + column * (Double(c) + 0.5), y: 10 + row * (Double((place + lead) / 7) + 0.5) - 8 * u * u, width: width, height: width * Self.shape, alpha: 1)
        }
        weekdayLabels(Self.weekdayInitials, column, inset: 16, y: h - 9)
    }

    /// Seven tall seats: the longer the night, the taller.
    private mutating func week(_ used: [Int], _ house: HouseNights, _ w: Double, _ h: Double) {
        let column = (w - 28) / 7, most = Double(max(1, used.map { min(house.nights[$0].minutes, HouseNights.longestNight) }.max() ?? 1))
        let small = h * 0.16, tall = h - 64
        for (c, index) in used.enumerated() {
            let u = Double(c - 3) / 3, minutes = Double(min(house.nights[index].minutes, HouseNights.longestNight))
            let height = small + (minutes > 0 ? minutes / most * (tall - small) : 0)
            frames[index] = Frame(x: 14 + column * (Double(c) + 0.5), y: h - 44 - height / 2 - 14 * u * u, width: min(column - 7, 90), height: height, alpha: 1)
        }
        let names = Self.weekdayNames
        for c in 0..<7 { let u = Double(c - 3) / 3; labels.append(Label(text: names[c], x: 14 + column * (Double(c) + 0.5), y: h - 24 - 14 * u * u)) }
    }

    /// A pile for each weekday, longest nights at the bottom.
    private mutating func weekdays(_ lit: [Int], _ house: HouseNights, _ w: Double, _ h: Double) {
        let column = (w - 28) / 7, floor = h - 28
        var piles = [[Int]](repeating: [], count: 7)
        for index in lit { piles[house.weekday(house.nights[index])].append(index) }
        let deepest = max(1, piles.map(\.count).max() ?? 1)
        // As many abreast as makes the seats biggest.
        var abreast = 1, width = 0.0
        for n in 1...8 {
            let rows = Double((deepest + n - 1) / n)
            let fits = min((column - 6) / Double(n) - 1.5, ((floor - 6) / rows - 2.5) / Self.shape, 30)
            if fits > width { (abreast, width) = (n, fits) }
        }
        for (c, pile) in piles.enumerated() {
            for (place, index) in pile.enumerated() {
                let across = Double(place % abreast) - Double(abreast - 1) / 2
                frames[index] = Frame(x: 14 + column * (Double(c) + 0.5) + across * (width + 1.5),
                                      y: floor - Double(place / abreast) * (width * Self.shape + 2.5) - width * Self.shape / 2, width: width, height: width * Self.shape, alpha: 1)
            }
        }
        weekdayLabels(Self.weekdayNames, column, inset: 14, y: h - 10)
    }

    private mutating func longest(_ sorted: [Int], _ nights: [HouseNights.Night], _ w: Double, _ h: Double) {
        guard let first = sorted.first else { return }
        let step = min((w - 32) / Double(sorted.count), 34), start = (w - step * Double(sorted.count)) / 2
        for (place, index) in sorted.enumerated() {
            let height = max(6, (h - 40) * Double(nights[index].minutes) / Double(nights[first].minutes))
            frames[index] = Frame(x: start + step * (Double(place) + 0.5), y: h - 16 - height / 2, width: max(step * 0.7, step - 3), height: height, alpha: 1)
        }
    }

    /// A row for each year, a seat for each month.
    private mutating func allTime(_ months: [HouseNights.Month], offset: Int, _ w: Double, _ h: Double) {
        guard !months.isEmpty else { return }
        let gutter = 32.0, column = (w - gutter - 14) / 12, rows = months.count / 12
        let row = min((h - 12) / Double(rows), 64), top = (h - row * Double(rows)) / 2 + 4
        let width = min(column - 4, (row - 4) / 1.05, 34)
        for (place, month) in months.enumerated() {
            let u = (Double(place % 12) - 5.5) / 5.5, y = top + row * (Double(place / 12) + 0.5)
            frames[offset + place] = Frame(x: gutter + column * (Double(place % 12) + 0.5), y: y - 6 * u * u, width: width, height: min(row - 4, width * Self.shape), alpha: 1)
            if place % 12 == 0 { labels.append(Label(text: String(format: "’%02d", month.year % 100), x: 17, y: y - 6)) }
        }
    }

    private mutating func weekdayLabels(_ names: [String], _ column: Double, inset: Double, y: Double) {
        for c in 0..<7 { labels.append(Label(text: names[c], x: inset + column * (Double(c) + 0.5), y: y)) }
    }

    private static var weekdayInitials: [String] {
        let names = Calendar.house.veryShortStandaloneWeekdaySymbols
        return Array(names[1...]) + [names[0]]
    }

    /// Monday first, like the seats.
    private static var weekdayNames: [String] {
        let names = Calendar.house.shortStandaloneWeekdaySymbols
        return Array(names[1...]) + [names[0]]
    }
}
