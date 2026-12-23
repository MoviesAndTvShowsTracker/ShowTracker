import SwiftUI

struct ProgressTrack: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var progress: Double
    var completed: Bool = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.border)
                Capsule()
                    .fill(completed ? theme.olive : theme.accent)
                    .frame(width: fillWidth(in: geo.size.width))
            }
        }
        .animation(reduceMotion ? nil : MarqueeMotion.standard, value: progress)
        .animation(reduceMotion ? nil : MarqueeMotion.standard, value: completed)
        .frame(height: 6)
    }

    private func fillWidth(in total: CGFloat) -> CGFloat {
        let clamped = min(max(progress, 0), 1)
        if clamped <= 0 { return 0 }
        return max(6, total * clamped)
    }
}

struct EmptyDiaryCard: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let message: String
    var chip: String = "Lobby"
    var cta: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                OliveChip(text: chip)
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(theme.ink)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(theme.inkMuted)
                if let cta, let action {
                    Button(cta, action: action)
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, 4)
                }
            }
        }
    }
}
