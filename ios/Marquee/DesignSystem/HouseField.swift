import SwiftUI

/// The search field used inside a page.
struct HouseField: View {
    @Environment(\.marqueeTheme) private var theme
    @FocusState private var focused: Bool
    let prompt: String
    @Binding var text: String
    /// For a page that changes while you type.
    var editing: Binding<Bool>? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(theme.muted))
                .houseText(.row)
                .foregroundStyle(theme.ink)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(theme.muted).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .padding(.trailing, -14)
                .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 48)
        .background(theme.soft, in: Capsule())
        .overlay { if focused { Capsule().strokeBorder(theme.fill, lineWidth: 2) } }
        .contentShape(Capsule())
        .onTapGesture { focused = true }
        .onChange(of: focused) { editing?.wrappedValue = focused }
        .onChange(of: editing?.wrappedValue) { _, wanted in if let wanted, wanted != focused { focused = wanted } }
    }
}
