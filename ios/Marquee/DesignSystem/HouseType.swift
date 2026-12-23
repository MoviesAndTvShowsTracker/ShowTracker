import SwiftUI

/// The type scale (spec section 6). Every size follows the phone's text size.
enum HouseText: CaseIterable {
    case display, title, heading, section, row, body, caption, small

    var size: CGFloat {
        switch self {
        case .display: 46
        case .title: 32
        case .heading: 23
        case .section: 19
        case .row, .body: 17
        case .caption: 15
        case .small: 13
        }
    }

    /// Share of the size, so large words sit tighter than small ones.
    var tracking: CGFloat {
        switch self {
        case .display: -0.05
        case .title: -0.04
        case .heading: -0.02
        case .section: -0.01
        default: 0
        }
    }

    var style: Font.TextStyle {
        switch self {
        case .display, .title: .largeTitle
        case .heading: .title2
        case .section: .title3
        case .row, .body: .body
        case .caption: .subheadline
        case .small: .footnote
        }
    }

    private static let weights = ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"]

    private var weightIndex: Int {
        switch self {
        case .body, .caption: 1
        case .row, .small: 2
        case .heading, .section: 3
        case .display, .title: 4
        }
    }

    /// `bold` is the phone's Bold Text setting: one step heavier.
    func fontName(bold: Bool) -> String {
        "Figtree-" + Self.weights[min(weightIndex + (bold ? 1 : 0), Self.weights.count - 1)]
    }
}

extension Font {
    static func house(_ role: HouseText, bold: Bool = false) -> Font {
        .custom(role.fontName(bold: bold), size: role.size, relativeTo: role.style)
    }
}

private struct HouseTextModifier: ViewModifier {
    @Environment(\.legibilityWeight) private var legibilityWeight
    let role: HouseText

    func body(content: Content) -> some View {
        content
            .font(.house(role, bold: legibilityWeight == .bold))
            .tracking(role.size * role.tracking)
    }
}

extension View {
    func houseText(_ role: HouseText) -> some View {
        modifier(HouseTextModifier(role: role))
    }
}
