import SwiftUI

/// House: remove in Task 36. Old name for the logo.
struct BrandMark: View {
    var size: CGFloat = 64
    var lit = false

    var body: some View {
        HouseMark(size: size * 0.7)
    }
}
