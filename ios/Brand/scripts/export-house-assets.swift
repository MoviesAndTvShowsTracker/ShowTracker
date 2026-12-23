// Draws the app icons, the launch mark and the SVG from the one set of logo shapes.
//
//   cd ios && swiftc -parse-as-library Marquee/DesignSystem/HouseMarkGeometry.swift \
//     Brand/scripts/export-house-assets.swift -o /tmp/export-house && /tmp/export-house
//
// Run it from ios/. Outputs: AppIcon (any, dark, tinted), LaunchMark (day and night, 1x to 3x), Brand/house-mark.svg.

import AppKit

@main
enum ExportHouse {
    struct Look {
        let outer: UInt32, inner: UInt32
        static let day = Look(outer: 0x6B1230, inner: 0xD8412F)
        static let night = Look(outer: 0xFFB8A0, inner: 0xFF5C43)
        static let unlitDay = Look(outer: 0xF5DFDC, inner: 0xF5DFDC)
        static let unlitNight = Look(outer: 0x54202E, inner: 0x54202E)
        static let tinted = Look(outer: 0xFFFFFF, inner: 0xFFFFFF)
    }

    static func color(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// `width` is how wide the whole drawing is, centred in the canvas.
    static func draw(canvas: CGSize, width: CGFloat, look: Look, screen: UInt32, ground: UInt32?) -> CGImage {
        let alpha: CGImageAlphaInfo = ground == nil ? .premultipliedLast : .noneSkipLast
        let context = CGContext(
            data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue
        )!
        if let ground {
            context.setFillColor(color(ground))
            context.fill(CGRect(origin: .zero, size: canvas))
        }
        let bounds = HouseMarkGeometry.bounds
        let scale = width / bounds.width
        context.translateBy(x: canvas.width / 2, y: canvas.height / 2)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -bounds.midX, y: -bounds.midY)
        for seat in HouseMarkGeometry.seats {
            context.addPath(seat.path)
            context.setFillColor(color(seat.isOuter ? look.outer : look.inner))
            context.fillPath()
        }
        context.addPath(HouseMarkGeometry.screenPath)
        context.setFillColor(color(screen))
        context.fillPath()
        return context.makeImage()!
    }

    static func write(_ image: CGImage, _ path: String) throws {
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        print(path)
    }

    static func hex(_ value: UInt32) -> String { "#" + String(format: "%06X", value) }

    static func main() throws {
        let assets = "Marquee/Resources/Assets.xcassets"
        let icon = CGSize(width: 1024, height: 1024)
        let icons = "\(assets)/AppIcon.appiconset"
        try write(draw(canvas: icon, width: 800, look: .day, screen: Look.day.outer, ground: 0xFFCBB8), "\(icons)/AppIcon.png")
        try write(draw(canvas: icon, width: 800, look: .night, screen: Look.night.outer, ground: 0x4A0C22), "\(icons)/AppIcon-dark.png")
        try write(draw(canvas: icon, width: 800, look: .tinted, screen: 0xFFFFFF, ground: 0x000000), "\(icons)/AppIcon-tinted.png")

        // 144 x 80 points, the frame of HouseMark(size: 96).
        for scale in 1...3 {
            let size = CGSize(width: 144 * scale, height: 80 * scale)
            let name = "\(assets)/LaunchMark.imageset/LaunchMark"
            try write(draw(canvas: size, width: size.width, look: .unlitDay, screen: Look.day.outer, ground: nil), "\(name)@\(scale)x.png")
            try write(draw(canvas: size, width: size.width, look: .unlitNight, screen: Look.night.outer, ground: nil), "\(name)-dark@\(scale)x.png")
        }

        let b = HouseMarkGeometry.bounds
        var svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"\(b.minX) \(b.minY) \(b.width) \(b.height)\">\n"
        for seat in HouseMarkGeometry.seats {
            let shape = seat.isOuter
                ? "x=\"-15.5\" y=\"-92\" width=\"31\" height=\"36\" rx=\"14.3\" fill=\"\(hex(Look.day.outer))\""
                : "x=\"-12.5\" y=\"-49.5\" width=\"25\" height=\"29\" rx=\"11.5\" fill=\"\(hex(Look.day.inner))\""
            svg += "  <rect \(shape) transform=\"translate(60 99) rotate(\(seat.angle))\"/>\n"
        }
        svg += "  <rect x=\"41\" y=\"93\" width=\"38\" height=\"11\" rx=\"5.5\" fill=\"\(hex(Look.day.outer))\"/>\n</svg>\n"
        try svg.write(toFile: "Brand/house-mark.svg", atomically: true, encoding: .utf8)
        print("Brand/house-mark.svg")
    }
}
