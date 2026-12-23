import SwiftUI

/// The way in, on You: invite someone, see your invite, or open the page for the two of you.
struct WatchingWithRow: View {
    @Environment(\.marqueeTheme) private var theme
    private let store = PairStore.shared
    @State private var inviting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Watching with").houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
            Group {
                if store.isOn {
                    NavigationLink { PairView() } label: { row }
                } else {
                    Button { inviting = true } label: { row }
                }
            }
            .buttonStyle(PressableRowStyle())
            .accessibilityIdentifier("watching-with")
        }
        .sheet(isPresented: $inviting) { InviteSheet() }
    }

    private var row: some View {
        HStack(spacing: 14) {
            SeatPair(you: true, them: store.isOn, width: 26).frame(width: 62)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).houseText(.row).foregroundStyle(theme.ink)
                Text(detail).houseText(.caption).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 66)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch store.pair.status {
        case .none: "Watch with someone"
        case .waiting: "Waiting for a yes"
        case .on: store.name
        }
    }

    private var detail: String {
        switch store.pair.status {
        case .none: return "Stay on the same episode"
        case .waiting: return "Your invite is open for a day"
        case .on:
            if let first = store.asking.first { return store.asking.count == 1 ? "Wants to share \(first.title)" : "Wants to share \(store.asking.count) more shows" }
            return store.shared.isEmpty ? "No shows yet" : "\(PairWords.shows(store.shared.count)) together"
        }
    }
}
