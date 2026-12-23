import XCTest
@testable import Marquee

final class PosterColourTests: XCTestCase {
    private func image(_ fill: UIColor, border: UIColor? = nil) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 92, height: 138), format: format).image { context in
            (border ?? fill).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 92, height: 138))
            fill.setFill()
            context.fill(CGRect(x: 16, y: 16, width: 60, height: 106))
        }.cgImage!
    }

    private func parts(_ rgb: UInt32) -> [Int] { [Int(rgb >> 16 & 255), Int(rgb >> 8 & 255), Int(rgb & 255)] }

    func testRedInABlackBorderIsRed() throws {
        let rgb = parts(try XCTUnwrap(PosterColour.dominant(image(UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1), border: .black))))
        XCTAssertGreaterThan(rgb[0], 150)
        XCTAssertLessThan(rgb[1], 70)
    }

    func testBlackIsNearBlack() throws {
        XCTAssertTrue(parts(try XCTUnwrap(PosterColour.dominant(image(.black)))).allSatisfy { $0 < 20 })
    }

    func testRunsRoundTheRainbowThenLightToDark() {
        let order: [UInt32] = [0xC02020, 0xE08020, 0x30A040, 0x2050C0, 0x8020A0, 0xFFFFFF, 0x808080, 0x101010]
        XCTAssertEqual(order.shuffled().sorted { PosterColour.sortKey($0) < PosterColour.sortKey($1) }, order)
    }
}
