import SwiftUI

/// The "…" sheet: a title and a short list of things to do.
struct ShowActionsSheet: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let title: String
    let link: URL
    let actions: [ShowAction]
    let run: (ShowAction) -> Void
    @State private var height: CGFloat = 440

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .houseText(.section)
                    .foregroundStyle(theme.ink)
                    .padding(.bottom, 8)
                ForEach(actions, id: \.self) { action in
                    Rectangle().fill(theme.line).frame(height: 1)
                    if action == .share {
                        ShareLink(item: link, message: Text(title)) { row(action) }
                    } else {
                        Button {
                            dismiss()
                            run(action)
                        } label: { row(action) }
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(theme.ground)
    }

    private func row(_ action: ShowAction) -> some View {
        HStack(spacing: 16) {
            Image(systemName: action.symbol)
                .font(.body.weight(.semibold))
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(action.title).houseText(.row)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.ink)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}
