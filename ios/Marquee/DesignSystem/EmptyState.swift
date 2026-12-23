import SwiftUI

/// Nothing here yet: one line, and one thing to do about it.
struct EmptyState: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    let button: String?
    let action: (() -> Void)?

    init(_ text: String, button: String? = nil, action: (() -> Void)? = nil) {
        self.text = text
        self.button = button
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(text)
                .houseText(.heading)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let button, let action {
                Button(button, action: action).buttonStyle(HousePillStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

/// The line under still shapes when the server is slow to wake.
struct SlowServerLine: View {
    @Environment(\.marqueeTheme) private var theme
    @State private var slow = false

    var body: some View {
        Text("Waking the server up. Nearly there.")
            .houseText(.caption)
            .foregroundStyle(theme.muted)
            .opacity(slow ? 1 : 0)
            .accessibilityHidden(!slow)
            .task {
                try? await Task.sleep(for: .seconds(ScreenState.slowAfter))
                withAnimation(MarqueeMotion.reduced) { slow = true }
            }
    }
}

/// Kept what was on screen, couldn't get anything newer.
struct StaleLine: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .houseText(.caption)
            .foregroundStyle(theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
    }
}
