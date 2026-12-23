import SwiftUI

/// What just happened, and a way back. Floats above the tab bar.
struct UndoBar: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    let undo: (() -> Void)?

    init(text: String, undo: (() -> Void)?) {
        self.text = text
        self.undo = undo
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .houseText(.row)
                .foregroundStyle(theme.ground)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo {
                Button(action: undo) {
                    Text("Undo")
                        .houseText(.row)
                        .underline()
                        .foregroundStyle(theme.ground)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(minHeight: 54)
        .background(theme.ink, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 13, y: 10)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 18)
    }
}

extension View {
    /// Shows the last log for 5 seconds, or until it's dismissed when VoiceOver is on.
    func undoBar(_ model: UpNextModel) -> some View {
        modifier(UndoBarHost(model: model))
    }
}

private struct UndoBarHost: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let model: UpNextModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    UndoBar(text: toast.title) { Task { await model.undoLast() } }
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAction(.escape) { model.toast = nil }
                        .accessibilityAction(named: "Dismiss") { model.toast = nil }
                        .task(id: toast.id) {
                            AccessibilityNotification.Announcement("\(toast.title). Undo is at the bottom of the screen.").post()
                            guard !voiceOver, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
                            if model.toast?.id == toast.id { model.toast = nil }
                        }
                }
            }
            .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: model.toast)
    }
}
