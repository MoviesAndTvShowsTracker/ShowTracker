import SwiftUI
import XCTest
@testable import Marquee

@MainActor
final class ThemeTests: XCTestCase {
    func testFontsAreBundled() {
        for name in ["Figtree-Regular", "Figtree-Medium", "Figtree-SemiBold", "Figtree-Bold", "Figtree-ExtraBold"] {
            XCTAssertNotNil(UIFont(name: name, size: 17), name)
        }
    }

    func testTextPairsPassAA() {
        for scheme in [ColorScheme.light, .dark] {
            let t = MarqueeTheme.resolve(colorScheme: scheme)
            let pairs: [(String, Color, Color)] = [
                ("ink/ground", t.ink, t.ground), ("muted/ground", t.muted, t.ground), ("muted/soft", t.muted, t.soft),
                ("fill/tint", t.fill, t.tint), ("onFill/fill", t.onFill, t.fill), ("muted/tint", t.muted, t.tint),
            ]
            for (name, fg, bg) in pairs {
                XCTAssertGreaterThanOrEqual(contrast(fg, bg), 4.5, "\(name) \(scheme)")
            }
            XCTAssertGreaterThanOrEqual(contrast(t.seat, t.seatOff), 3, "seat/seatOff \(scheme)")
        }
    }

    func testBoldTextMovesEveryWeightUpOneStep() {
        XCTAssertEqual(HouseText.body.fontName(bold: false), "Figtree-Medium")
        XCTAssertEqual(HouseText.body.fontName(bold: true), "Figtree-SemiBold")
        XCTAssertEqual(HouseText.row.fontName(bold: true), "Figtree-Bold")
        XCTAssertEqual(HouseText.title.fontName(bold: true), "Figtree-ExtraBold")
    }

    private func contrast(_ a: Color, _ b: Color) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private func luminance(_ color: Color) -> Double {
        let c = color.resolve(in: EnvironmentValues())
        return 0.2126 * Double(c.linearRed) + 0.7152 * Double(c.linearGreen) + 0.0722 * Double(c.linearBlue)
    }
}
