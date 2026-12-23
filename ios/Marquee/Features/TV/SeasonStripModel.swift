import Foundation

struct SeasonInfo: Equatable, Hashable {
    let number: Int
    let episodeCount: Int
}

/// The seasons as bars: height is how many episodes, fill is how many you've watched.
struct SeasonStripModel: Equatable {
    struct Bar: Equatable {
        let season: Int
        let height: Double
        let fill: Double
    }

    enum Style { case hidden, strip, menu }

    static let tallest: Double = 54
    static let shortest: Double = 8

    let bars: [Bar]

    init(seasons: [SeasonInfo], watchedKeys: Set<String>) {
        var watched: [Int: Int] = [:]
        for key in watchedKeys {
            if let season = key.split(separator: "-").first.flatMap({ Int($0) }) { watched[season, default: 0] += 1 }
        }
        let real = seasons.filter { $0.number > 0 && $0.episodeCount > 0 }.sorted { $0.number < $1.number }
        let most = Double(real.map(\.episodeCount).max() ?? 1)
        bars = real.map { season in
            let count = Double(season.episodeCount)
            return Bar(
                season: season.number,
                height: max(Self.shortest, count / most * Self.tallest),
                fill: min(1, Double(watched[season.number] ?? 0) / count)
            )
        }
    }

    var style: Style {
        switch bars.count {
        case 0...1: .hidden
        case 2...70: .strip
        default: .menu
        }
    }

    /// The season under a finger, or the first or last one past either end.
    func season(at x: CGFloat, width: CGFloat, rightToLeft: Bool = false) -> Int {
        guard !bars.isEmpty, width > 0 else { return 1 }
        let along = rightToLeft ? width - x : x
        let index = Int((along / width * CGFloat(bars.count)).rounded(.down))
        return bars[min(max(index, 0), bars.count - 1)].season
    }
}
