import SwiftUI

/// A sheet as tall as what's in it, with its buttons always in reach.
struct TogetherSheet<Content: View, Buttons: View>: View {
    @Environment(\.marqueeTheme) private var theme
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @State private var tall: CGFloat = 420
    @State private var foot: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 34)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) { buttons }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(theme.ground, ignoresSafeAreaEdges: .bottom)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foot = $0 }
        }
        .presentationDetents([.height(tall + foot)])
        .presentationDragIndicator(.visible)
        .presentationBackground(theme.ground)
    }
}

/// A title and a line about it. Centred under the seats, or at the start of a list.
struct SheetWords: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let detail: String
    var centred = true

    var body: some View {
        VStack(alignment: centred ? .center : .leading, spacing: 6) {
            Text(title).houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            Text(detail).houseText(.body).foregroundStyle(theme.muted)
        }
        .multilineTextAlignment(centred ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: centred ? .center : .leading)
        .accessibilityElement(children: .contain)
    }
}

/// The main button on these sheets. Shows it's working, and can't be pressed twice.
struct BusyButton: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let busy: Bool
    let action: () async -> Void

    var body: some View {
        Button { Task { await action() } } label: {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(theme.onFill) }
            }
        }
        .buttonStyle(HousePillStyle(wide: true))
        .disabled(busy)
        .accessibilityLabel(title)
    }
}

/// A quieter choice under the main button.
struct TextButton: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .houseText(.row)
                .foregroundStyle(theme.fill)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
    }
}

/// What went wrong, above the button that caused it.
struct ProblemLine: View {
    @Environment(\.marqueeTheme) private var theme
    let text: String?

    var body: some View {
        if let text {
            Label(text, systemImage: "exclamationmark.circle.fill")
                .houseText(.caption)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
        }
    }
}

/// One show and whether it's shared.
struct ShareRow: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let show: PairShow
    let detail: String
    @Binding var on: Bool

    var body: some View {
        Toggle(isOn: $on) {
            if typeSize.isAccessibilitySize {
                // The words need the picture's room.
                VStack(alignment: .leading, spacing: 2) {
                    Text(show.title).houseText(.row).foregroundStyle(theme.ink)
                    Text(detail).houseText(.caption).foregroundStyle(theme.muted)
                }
                .padding(.vertical, 10)
            } else {
                TitleLine(title: show.route, name: show.title, posterPath: show.poster, detail: detail)
            }
        }
            .tint(theme.seat)
            .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
            .onChange(of: on) { Haptics.tick() }
    }
}

extension PairShow {
    /// Every show you've started, the ones you could share: watching, then on hold, then finished. Latest first in each.
    static func mine(_ entries: [LibraryEntry]) -> [PairShow] {
        let shows = entries.filter { $0.kind == .tv }.sorted { ($0.activityAt ?? .distantPast) > ($1.activityAt ?? .distantPast) }
        let watching = shows.filter { $0.lists.contains(.watching) }, paused = shows.filter { $0.lists.contains(.paused) }
        let finished = shows.filter { $0.lists.contains(.watched) && $0.lists.isDisjoint(with: [.watching, .paused]) }
        return (watching + paused + finished)
            .map { PairShow(tvId: $0.id, title: $0.title, poster: $0.posterPath) }
    }
}
