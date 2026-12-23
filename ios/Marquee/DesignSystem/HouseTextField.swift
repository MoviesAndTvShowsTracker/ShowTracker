import SwiftUI

/// One question: its name above, what's wrong below.
struct HouseTextField: View {
    @Environment(\.marqueeTheme) private var theme
    @FocusState private var focused: Bool
    let title: String
    @Binding var text: String
    var secure = false
    var problem: String?
    var content: UITextContentType?
    var keyboard = UIKeyboardType.default
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).houseText(.caption).foregroundStyle(theme.muted).accessibilityHidden(true)
            HStack(spacing: 8) {
                Group {
                    if secure, !shown { SecureField(title, text: $text, prompt: Text("")) } else { TextField(title, text: $text, prompt: Text("")) }
                }
                .houseText(.row)
                .foregroundStyle(theme.ink)
                .focused($focused)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(content == .givenName || content == .familyName ? .words : .never)
                .autocorrectionDisabled()
                if secure {
                    Button(shown ? "Hide password" : "Show password", systemImage: shown ? "eye.slash" : "eye") {
                        shown.toggle()
                        focused = true
                    }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(theme.muted)
                    .frame(width: 44, height: 44)
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, secure ? 6 : 18)
            .frame(minHeight: 54)
            .background(theme.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(problem == nil ? theme.fill : theme.seat, lineWidth: 2).opacity(focused || problem != nil ? 1 : 0) }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            if let problem {
                Text(problem).houseText(.caption).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(MarqueeMotion.reduced, value: problem)
    }
}
