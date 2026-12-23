import XCTest
@testable import Marquee

@MainActor
final class WallLayoutTests: XCTestCase {
    func testThreeAcross() {   // width 370, gap 8 → tile 118 × 177
        XCTAssertEqual(
            WallMath.frame(index: 4, columns: 3, gap: 8, width: 370),
            CGRect(x: 126, y: 185, width: 118, height: 177)
        )
    }

    func testBlendEndsExactlyOnEachSize() {
        let a = WallMath.frame(index: 7, columns: 5, gap: 4, width: 370)
        let b = WallMath.frame(index: 7, columns: 3, gap: 8, width: 370)
        XCTAssertEqual(WallMath.frame(index: 7, from: .five, to: .three, progress: 0, width: 370), a)
        XCTAssertEqual(WallMath.frame(index: 7, from: .five, to: .three, progress: 1, width: 370), b)
    }

    func testLandingUsesSpeed() {
        XCTAssertEqual(WallMath.landing(from: .five, scale: 1.1, velocity: 0), .five)
        XCTAssertEqual(WallMath.landing(from: .five, scale: 1.1, velocity: 3), .three)
        XCTAssertEqual(WallMath.landing(from: .two, scale: 2, velocity: 3), .two)
        XCTAssertEqual(WallMath.landing(from: .two, scale: 0.17, velocity: 0), .twelve)
    }

    func testPositionFollowsTileWidth() {
        let wide = WallMath.tileWidth(.three, width: 370)
        XCTAssertEqual(WallMath.position(tileWidth: wide, width: 370), 3, accuracy: 0.0001)
        XCTAssertEqual(WallMath.position(tileWidth: 5, width: 370), 0)
        XCTAssertEqual(WallMath.position(tileWidth: 900, width: 370), 4)
    }

    /// Whole sizes match the plain grid wherever the wall is held; between sizes the held tile sits on its own blend.
    func testAnchoredFramesMatchTheGridAtEachEnd() {
        let layout = WallLayout()
        layout.configure(count: 2000, width: 370)
        for (position, zoom) in [(2.0, WallZoom.five), (3.0, .three)] {
            layout.position = position
            layout.anchor = 1200
            for index in [0, 1199, 1200, 1203, 1999] {
                let expected = WallMath.frame(index: index, columns: zoom.rawValue, gap: zoom.gap, width: 370)
                XCTAssertEqual(layout.frame(at: index).minY, expected.minY, accuracy: 0.01)
                XCTAssertEqual(layout.frame(at: index).width, expected.width, accuracy: 0.01)
            }
        }
    }

    func testVisibleItemsMissNothing() {
        let layout = WallLayout()
        layout.configure(count: 2000, width: 370)
        layout.anchor = 900
        for position in [0.0, 0.4, 1.0, 1.7, 2.5, 3.2, 4.0] {
            layout.position = position
            let middle = layout.frame(at: 900)
            let area = CGRect(x: 0, y: middle.midY - 400, width: 370, height: 800)
            let found = Set(layout.indexes(in: area))
            let expected = Set((0..<2000).filter { layout.frame(at: $0).intersects(area) })
            XCTAssertEqual(found, expected, "position \(position)")
            XCTAssertFalse(found.isEmpty)
        }
    }

    func testLayoutOf2000Under2ms() {
        let layout = WallLayout()
        layout.configure(count: 2000, width: 370)
        layout.anchor = 1000
        layout.position = 0.5
        let middle = layout.frame(at: 1000).midY
        let area = CGRect(x: 0, y: middle - 450, width: 370, height: 900)
        let clock = ContinuousClock()
        let runs = (0..<30).map { _ in clock.measure { _ = layout.layoutAttributesForElements(in: area) } }.sorted()
        XCTAssertLessThan(runs[15], .milliseconds(2))
    }
}
