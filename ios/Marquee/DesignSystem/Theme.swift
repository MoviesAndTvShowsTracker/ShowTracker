import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// House colours (spec section 5): a cinema with the lights up by day and down at night.
struct MarqueeTheme {
    let ground: Color
    /// Controls and grouped rows.
    let soft: Color
    /// Hairlines only.
    let line: Color
    let ink: Color
    let muted: Color
    /// Main button and selected control.
    let fill: Color
    let onFill: Color
    /// Lit seats, progress and the dial. Shapes only: too light for text by day.
    let seat: Color
    let seatOff: Color
    /// One highlighted card per screen.
    let tint: Color

    static let day = MarqueeTheme(
        ground: Color(hex: 0xFFFFFF),
        soft: Color(hex: 0xF7EFF0),
        line: Color(hex: 0xF0E5E7),
        ink: Color(hex: 0x24141A),
        muted: Color(hex: 0x66525A),
        fill: Color(hex: 0x6B1230),
        onFill: Color(hex: 0xFFFFFF),
        seat: Color(hex: 0xD8412F),
        seatOff: Color(hex: 0xF5DFDC),
        tint: Color(hex: 0xFFE3D9)
    )

    static let night = MarqueeTheme(
        ground: Color(hex: 0x22080F),
        soft: Color(hex: 0x3B1320),
        line: Color(hex: 0x451A28),
        ink: Color(hex: 0xFFEEE7),
        muted: Color(hex: 0xD3AAA9),
        fill: Color(hex: 0xFFB8A0),
        onFill: Color(hex: 0x3D0A1B),
        seat: Color(hex: 0xFF5C43),
        seatOff: Color(hex: 0x54202E),
        tint: Color(hex: 0x571527)
    )

    /// The dark red room itself, the same day and night. For a whole section, never a card.
    static let velvet = MarqueeTheme(
        ground: Color(hex: 0x6B1230),
        soft: Color(hex: 0x832D42),
        line: Color(hex: 0x8D3A4E),
        ink: Color(hex: 0xFFFFFF),
        muted: Color(hex: 0xF3C3B8),
        fill: Color(hex: 0xFFB8A0),
        onFill: Color(hex: 0x3D0A1B),
        seat: Color(hex: 0xFF5C43),
        seatOff: Color(hex: 0x832D42),
        tint: Color(hex: 0x7D2341)
    )

    /// The lit stage at the top of You.
    static func stage(_ scheme: ColorScheme) -> MarqueeTheme {
        let base = resolve(colorScheme: scheme)
        return MarqueeTheme(
            ground: Color(hex: scheme == .dark ? 0x571527 : 0xFFB8A0),
            soft: Color(hex: scheme == .dark ? 0x6A2A3C : 0xF0A590),
            line: base.line, ink: Color(hex: scheme == .dark ? 0xFFEEE7 : 0x3D0A1B), muted: Color(hex: scheme == .dark ? 0xE3BDB8 : 0x5E2632),
            fill: base.fill, onFill: base.onFill, seat: base.seat, seatOff: base.seatOff, tint: base.tint
        )
    }

    static func resolve(colorScheme: ColorScheme) -> MarqueeTheme {
        colorScheme == .dark ? night : day
    }
}

private struct MarqueeThemeKey: EnvironmentKey {
    static let defaultValue = MarqueeTheme.resolve(colorScheme: .light)
}

extension EnvironmentValues {
    var marqueeTheme: MarqueeTheme {
        get { self[MarqueeThemeKey.self] }
        set { self[MarqueeThemeKey.self] = newValue }
    }
}

struct MarqueeThemeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = MarqueeTheme.resolve(colorScheme: colorScheme)
        content
            .environment(\.marqueeTheme, theme)
            .font(.house(.body))
            .tint(theme.fill)
    }
}

extension View {
    func marqueeTheme() -> some View {
        modifier(MarqueeThemeModifier())
    }
}

/// The five movements (spec section 8). Only `seat` bounces: that is the signature.
enum MarqueeMotion {
    /// Touch-down.
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.9)
    /// A seat lights, a check lands.
    static let seat = Animation.spring(response: 0.23, dampingFraction: 0.5)
    /// Sheets, image swaps, bars, menus.
    static let settle = Animation.spring(response: 0.36, dampingFraction: 1)
    /// Library tiles changing places.
    static let glide = Animation.spring(response: 0.42, dampingFraction: 1)
    /// Light spreading across the auditorium.
    static let lights = Animation.easeInOut(duration: 0.35)
    /// What movement becomes under Reduce Motion.
    static let reduced = Animation.easeInOut(duration: 0.15)
}
