import CoreGraphics
import Foundation

/// How many posters across.
enum WallZoom: Int, CaseIterable, Codable, Sendable {
    case twelve = 12, eight = 8, five = 5, three = 3, two = 2

    var gap: CGFloat {
        switch self {
        case .twelve: 1
        case .eight: 2
        case .five: 4
        case .three: 8
        case .two: 12
        }
    }

    var corner: CGFloat {
        switch self {
        case .twelve: 3
        case .eight: 4
        case .five: 7
        case .three: 10
        case .two: 14
        }
    }

    /// 0 for twelve across up to 4 for two across.
    var step: Int { Self.allCases.firstIndex(of: self)! }

    static func at(step: Int) -> WallZoom { allCases[min(max(step, 0), allCases.count - 1)] }
}

/// Where every poster sits, at each size and between sizes.
struct WallMath {
    static func tileWidth(_ zoom: WallZoom, width: CGFloat) -> CGFloat {
        tileWidth(columns: zoom.rawValue, gap: zoom.gap, width: width)
    }

    private static func tileWidth(columns: Int, gap: CGFloat, width: CGFloat) -> CGFloat {
        (width - gap * CGFloat(columns - 1)) / CGFloat(columns)
    }

    static func frame(index: Int, columns: Int, gap: CGFloat, width: CGFloat) -> CGRect {
        let tile = tileWidth(columns: columns, gap: gap, width: width)
        let height = tile * 1.5
        return CGRect(
            x: CGFloat(index % columns) * (tile + gap),
            y: CGFloat(index / columns) * (height + gap),
            width: tile,
            height: height
        )
    }

    static func frame(index: Int, from: WallZoom, to: WallZoom, progress: Double, width: CGFloat) -> CGRect {
        blend(
            frame(index: index, columns: from.rawValue, gap: from.gap, width: width),
            frame(index: index, columns: to.rawValue, gap: to.gap, width: width),
            progress
        )
    }

    static func blend(_ a: CGRect, _ b: CGRect, _ progress: Double) -> CGRect {
        if progress <= 0 { return a }
        if progress >= 1 { return b }
        let p = CGFloat(progress)
        return CGRect(
            x: a.minX + (b.minX - a.minX) * p,
            y: a.minY + (b.minY - a.minY) * p,
            width: a.width + (b.width - a.width) * p,
            height: a.height + (b.height - a.height) * p
        )
    }

    /// Which size a pinch ends on: where it was heading, not where it stopped.
    static func landing(from: WallZoom, scale: Double, velocity: Double) -> WallZoom {
        let heading = max(scale + velocity * 0.1, 0.05)
        return WallZoom.allCases.min { distance(from, $0, heading) < distance(from, $1, heading) }!
    }

    private static func distance(_ from: WallZoom, _ to: WallZoom, _ scale: Double) -> Double {
        abs(log(Double(from.rawValue) / Double(to.rawValue)) - log(scale))
    }

    /// The wall's size as one number, 0 (twelve across) to 4 (two across), from how wide a tile has become.
    static func position(tileWidth: CGFloat, width: CGFloat) -> Double {
        let widths = WallZoom.allCases.map { self.tileWidth($0, width: width) }
        guard tileWidth > widths[0] else { return 0 }
        for step in 1..<widths.count where tileWidth <= widths[step] {
            return Double(step - 1) + Double((tileWidth - widths[step - 1]) / (widths[step] - widths[step - 1]))
        }
        return Double(widths.count - 1)
    }

    static func tileWidth(position: Double, width: CGFloat) -> CGFloat {
        let step = min(max(Int(position), 0), WallZoom.allCases.count - 2)
        let a = tileWidth(.at(step: step), width: width), b = tileWidth(.at(step: step + 1), width: width)
        return a + (b - a) * CGFloat(position - Double(step))
    }
}
