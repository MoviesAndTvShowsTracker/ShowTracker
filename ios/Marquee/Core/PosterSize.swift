import CoreGraphics

/// TMDB serves posters at fixed widths. Pick the smallest that still looks sharp.
enum PosterSize {
    private static let widths: [CGFloat] = [92, 154, 185, 342, 500, 780]

    static func path(forWidth points: CGFloat, scale: CGFloat) -> String {
        let pixels = points * scale
        // Up to 10% of stretching can't be seen on a phone.
        let width = widths.first { $0 * 1.1 >= pixels } ?? 780
        return "w\(Int(width))"
    }
}
