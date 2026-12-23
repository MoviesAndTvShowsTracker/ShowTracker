import SwiftUI

struct SkeletonBlock: View {
    @Environment(\.marqueeTheme) private var theme
    var height: CGFloat = 16
    var width: CGFloat? = nil
    var radius: CGFloat = 10

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(theme.soft)
            .frame(width: width, height: height)
    }
}

struct RailSkeleton: View {
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(0..<5, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        SkeletonBlock(height: 165, width: 110, radius: 12)
                        SkeletonBlock(height: 12, width: 90)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
}
