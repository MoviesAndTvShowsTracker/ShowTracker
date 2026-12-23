import CoreGraphics
import Foundation

/// The colour a poster reads as, and where that sits when the library is sorted by colour.
enum PosterColour {
    /// Below this strength a colour reads as grey.
    private static let faint = 28.0
    private static let bands = 24

    /// Shrinks the poster and picks the strongest hue in it, as 0xRRGGBB. Mostly grey posters give their average.
    static func dominant(_ image: CGImage) -> UInt32? {
        let width = 24, height = 36, count = width * height
        var pixels = [UInt8](repeating: 0, count: count * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }

        var sums = [(weight: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: bands)
        var all = (r: 0.0, g: 0.0, b: 0.0)
        var colourful = 0
        for i in 0..<count {
            let r = Double(pixels[i * 4]), g = Double(pixels[i * 4 + 1]), b = Double(pixels[i * 4 + 2])
            all.r += r; all.g += g; all.b += b
            let c = lch(r, g, b)
            guard c.strength >= faint else { continue }
            colourful += 1
            let band = Int(c.hue / 360 * Double(bands)) % bands
            sums[band].weight += c.strength
            sums[band].r += r * c.strength; sums[band].g += g * c.strength; sums[band].b += b * c.strength
        }
        guard Double(colourful) >= Double(count) * 0.08, let best = sums.max(by: { $0.weight < $1.weight }) else {
            return pack(all.r / Double(count), all.g / Double(count), all.b / Double(count))
        }
        return pack(best.r / best.weight, best.g / best.weight, best.b / best.weight)
    }

    /// Red round to purple, then white, grey and black.
    static func sortKey(_ rgb: UInt32) -> Double {
        let c = lch(Double(rgb >> 16 & 255), Double(rgb >> 8 & 255), Double(rgb & 255))
        if c.strength < faint { return 1000 - c.light }
        return ((c.hue + 18).truncatingRemainder(dividingBy: 360) / 24).rounded() * 10 + (100 - c.light) / 20
    }

    private static func pack(_ r: Double, _ g: Double, _ b: Double) -> UInt32 {
        UInt32(r.rounded()) << 16 | UInt32(g.rounded()) << 8 | UInt32(b.rounded())
    }

    /// CIE LCh: lightness 0 to 100, strength, hue in degrees.
    private static func lch(_ r: Double, _ g: Double, _ b: Double) -> (light: Double, strength: Double, hue: Double) {
        let r = linear[Int(r)], g = linear[Int(g)], b = linear[Int(b)]
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116 }
        let x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047)
        let y = f(0.2126 * r + 0.7152 * g + 0.0722 * b)
        let z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
        let a = 500 * (x - y), bb = 200 * (y - z)
        let hue = atan2(bb, a) * 180 / .pi
        return (116 * y - 16, hypot(a, bb), hue < 0 ? hue + 360 : hue)
    }

    private static let linear: [Double] = (0...255).map {
        let c = Double($0) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
}
