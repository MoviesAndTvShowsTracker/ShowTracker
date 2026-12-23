import SwiftUI

/// House: remove in Task 36. Fixed day values for old screens that paint their own dark panels.
enum MarqueeColor {
    static let saltGrey = Color.white
    static let deepOlive = Color(hex: 0x24141A)
    static let oliveLeaf = Color(hex: 0x66525A)
    static let hibiscus = Color(hex: 0x6B1230)
    static let onAccent = Color.white
    static let olivePanelDark = Color(hex: 0x3B1320)
}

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

    static func resolve(colorScheme: ColorScheme) -> MarqueeTheme {
        colorScheme == .dark ? night : day
    }
}

// House: remove in Task 36. Old names, so screens not rebuilt yet still compile.
extension MarqueeTheme {
    var surface: Color { ground }
    var surfaceElevated: Color { soft }
    var inkMuted: Color { muted }
    var accent: Color { fill }
    var accentInk: Color { fill }
    var onAccent: Color { onFill }
    var olive: Color { ink }
    var oliveSoft: Color { soft }
    var border: Color { line }
    var skeleton: Color { soft }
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

/// House: remove in Task 36.
enum MarqueeType {
    static let labelTracking: CGFloat = 1.0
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

    // House: remove in Task 36.
    static let micro = press
    static let standard = settle
    static let handoff = settle
    static let reveal = settle
    static let zoom = settle
}

struct PressablePosterStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(MarqueeMotion.press, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.prepare() }
            }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(theme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(theme.accent.opacity(isEnabled ? 1 : 0.4))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(MarqueeMotion.micro, value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.marqueeTheme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(theme.olive)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(theme.oliveSoft)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(theme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(MarqueeMotion.micro, value: configuration.isPressed)
    }
}

struct OliveChip: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .tracking(MarqueeType.labelTracking)
            .textCase(.uppercase)
            .foregroundStyle(theme.olive)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.oliveSoft)
            .clipShape(Capsule())
    }
}

struct SectionKicker: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    var accented: Bool = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .tracking(MarqueeType.labelTracking)
            .textCase(.uppercase)
            .foregroundStyle(accented ? theme.ink : theme.olive)
    }
}

/// The "your numbers" surface: Deep Olive in light, elevated dark in dark mode.
struct OlivePanel: View {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(scheme == .dark ? MarqueeColor.olivePanelDark : MarqueeColor.deepOlive)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(MarqueeColor.saltGrey.opacity(scheme == .dark ? 0.1 : 0), lineWidth: 1)
            )
    }
}

struct GlassCard<Content: View>: View {
    @Environment(\.marqueeTheme) private var theme
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(theme.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(theme.border, lineWidth: 1)
                    )
            }
    }
}
