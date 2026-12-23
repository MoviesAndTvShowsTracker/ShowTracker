import UIKit

/// Works out only the posters on screen, so 2,000 cost the same as 50.
final class WallLayout: UICollectionViewLayout {
    /// 0 (twelve across) to 4 (two across). In between, every tile is part way from one size to the next.
    var position: Double = 3
    /// The tile being held still. Everything else is placed around it.
    var anchor = 0

    private var count = 0
    private var width: CGFloat = 0

    func configure(count: Int, width: CGFloat) {
        self.count = count
        self.width = width
    }

    private var step: Int { min(max(Int(position), 0), WallZoom.allCases.count - 2) }
    private var from: WallZoom { .at(step: step) }
    private var to: WallZoom { .at(step: step + 1) }
    private var progress: Double { position - Double(step) }

    /// Tiles set off at slightly different moments, so the wall turns like a flock and not a grid.
    private static let spread = 0.22

    private func progress(of index: Int) -> Double {
        let p = progress
        if p <= 0 || p >= 1 || index == anchor { return p }
        let late = Double((UInt32(truncatingIfNeeded: index) &* 2_654_435_761) >> 16 & 0xFF) / 255
        return min(max(p * (1 + Self.spread) - late * Self.spread, 0), 1)
    }

    private func grid(_ index: Int, _ zoom: WallZoom) -> CGRect {
        WallMath.frame(index: index, columns: zoom.rawValue, gap: zoom.gap, width: width)
    }

    /// Both ends of a tile's move, measured from the held tile.
    private func ends(_ index: Int, _ origin: (from: CGFloat, to: CGFloat, now: CGFloat)) -> (CGRect, CGRect) {
        (
            grid(index, from).offsetBy(dx: 0, dy: origin.now - origin.from),
            grid(index, to).offsetBy(dx: 0, dy: origin.now - origin.to)
        )
    }

    private var origin: (from: CGFloat, to: CGFloat, now: CGFloat) {
        let a = grid(anchor, from).minY, b = grid(anchor, to).minY
        return (a, b, a + (b - a) * CGFloat(min(max(progress, 0), 1)))
    }

    func frame(at index: Int) -> CGRect {
        let (a, b) = ends(index, origin)
        return WallMath.blend(a, b, progress(of: index))
    }

    func indexes(in rect: CGRect) -> [Int] {
        guard count > 0, width > 0 else { return [] }
        let origin = origin
        // Rows only ever go down the page, at both ends of the move, so the first candidate can be searched for.
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            let (a, b) = ends(middle, origin)
            if max(a.maxY, b.maxY) < rect.minY { low = middle + 1 } else { high = middle }
        }
        var found: [Int] = []
        for index in low..<count {
            let (a, b) = ends(index, origin)
            if min(a.minY, b.minY) > rect.maxY { break }
            if WallMath.blend(a, b, progress(of: index)).intersects(rect) { found.append(index) }
        }
        return found
    }

    // MARK: - UICollectionViewLayout

    override var collectionViewContentSize: CGSize {
        guard count > 0 else { return CGSize(width: width, height: 0) }
        let a = grid(count - 1, from).maxY, b = grid(count - 1, to).maxY
        return CGSize(width: width, height: a + (b - a) * CGFloat(min(max(progress, 0), 1)))
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        indexes(in: rect).map(attributes(at:))
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        indexPath.item < count ? attributes(at: indexPath.item) : nil
    }

    private func attributes(at index: Int) -> UICollectionViewLayoutAttributes {
        let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: index, section: 0))
        attributes.frame = frame(at: index)
        return attributes
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool { false }
}
