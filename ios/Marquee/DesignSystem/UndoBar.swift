import SwiftUI

/// What just happened, and whether it can be taken back.
struct UndoToast: Equatable {
    let id = UUID()
    let title: String
    var canUndo = true
    /// One more thing to do about it, like "Rate it".
    var action: String?
}

/// What just happened, and a way back. Floats above the tab bar.
struct UndoBar: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String
    var action: String?
    var act: () -> Void = {}
    let undo: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .houseText(.row)
                .foregroundStyle(theme.ground)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                if let action { button(action, act) }
                if let undo { button("Undo", undo) }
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

    private func button(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .houseText(.row)
                .underline()
                .foregroundStyle(theme.ground)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// Shows the last log for 5 seconds, or until it's dismissed when VoiceOver is on.
    func undoBar(_ model: UpNextModel) -> some View {
        undoBar(Binding { model.toast } set: { model.toast = $0 }) { await model.undoLast() }
    }

    func undoBar(_ toast: Binding<UndoToast?>, action: @escaping () -> Void = {}, undo: @escaping () async -> Void) -> some View {
        modifier(UndoBarHost(toast: toast, action: action, undo: undo))
    }
}

private struct UndoBarHost: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Binding var toast: UndoToast?
    let action: () -> Void
    let undo: () async -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let shown = toast {
                    UndoBar(text: shown.title, action: shown.action, act: action, undo: shown.canUndo ? { Task { await undo() } } : nil)
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAction(.escape) { toast = nil }
                        .accessibilityAction(named: "Dismiss") { toast = nil }
                        .task(id: shown.id) {
                            AccessibilityNotification.Announcement(shown.canUndo ? "\(shown.title). Undo is at the bottom of the screen." : shown.title).post()
                            guard !voiceOver, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
                            if toast?.id == shown.id { toast = nil }
                        }
                }
            }
            .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: toast)
    }
}
