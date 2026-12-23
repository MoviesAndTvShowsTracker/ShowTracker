import SwiftUI

/// A short note. The counter only appears near the limit.
struct DiaryNoteField: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var note: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Note")
                Spacer()
                if let counter = DiaryNote.counter(for: note) {
                    Text(counter).monospacedDigit().contentTransition(.numericText()).transition(.opacity)
                }
            }
            .houseText(.small)
            .foregroundStyle(theme.muted)
            .accessibilityHidden(true)
            TextField("What stuck with you?", text: $note, prompt: Text("What stuck with you?").foregroundStyle(theme.muted), axis: .vertical)
                .houseText(.body)
                .foregroundStyle(theme.ink)
                .lineLimit(2...7)
                .focused(focused)
                .onChange(of: note) { _, new in
                    let clamped = DiaryNote.clamped(new)
                    if clamped != new { note = clamped }
                }
                .accessibilityLabel("Note")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(theme.soft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            if focused.wrappedValue { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(theme.fill, lineWidth: 2) }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.press, value: DiaryNote.counter(for: note) != nil)
    }
}
