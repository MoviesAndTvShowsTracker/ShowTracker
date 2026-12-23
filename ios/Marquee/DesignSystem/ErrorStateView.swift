import SwiftUI

/// Nothing to show and it failed: what happened, and a way to try again.
struct ErrorStateView: View {
    @Environment(\.marqueeTheme) private var theme
    var title = "That didn't load."
    var message: String
    var retryTitle = "Try again"
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .houseText(.heading)
                .foregroundStyle(theme.ink)
            Text(message)
                .houseText(.body)
                .foregroundStyle(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let retry {
                Button(retryTitle, action: retry)
                    .buttonStyle(HousePillStyle())
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

struct InlineErrorBanner: View {
    @Environment(\.marqueeTheme) private var theme
    var message: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(message)
                .houseText(.caption)
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Retry", action: retry)
                    .houseText(.row)
                    .foregroundStyle(theme.fill)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 20)
    }
}
