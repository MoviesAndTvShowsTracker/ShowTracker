import SwiftUI

/// The two of you: every show you share, and the way out.
struct PairView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    private let store = PairStore.shared
    /// Switches in the middle of saving, as they'll be.
    @State private var saving: [String: Bool] = [:]
    @State private var adding = false
    @State private var stopping = false

    var body: some View {
        let shows = store.pair.shows, together = store.shared.reduce(0) { $0 + $1.together }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SeatPair(you: true, them: store.isOn, width: 74).frame(maxWidth: .infinity).padding(.top, 12).padding(.bottom, 22)
                SheetWords(title: "You and \(store.name)", detail: together == 1 ? "1 episode seen by you both" : "\(together.formatted()) episodes seen by you both")
                Text("Shows you share").houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader).padding(.top, 32).padding(.bottom, 6)
                if shows.isEmpty {
                    Text("None right now. Add one and \(store.name) can say yes to it.").houseText(.body).foregroundStyle(theme.muted).padding(.bottom, 12)
                }
                ForEach(shows) { show in
                    ShareRow(show: show, detail: detail(show), on: Binding { saving[show.tvId] ?? (show.sharing != .them) } set: { set(show, $0) })
                        .disabled(saving[show.tvId] != nil)
                }
                Button("Share another show") { adding = true }
                    .buttonStyle(HousePillStyle(kind: .soft, wide: true))
                    .padding(.top, 18)
                Text("\(store.name) sees how far you are in these, and your rating once they've watched. Never when you watched, and nothing else in your diary.")
                    .houseText(.caption).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 18).padding(.bottom, 10)
                TextButton(title: "Stop watching with \(store.name)") { stopping = true }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .background(theme.ground)
        .toolbarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
        .task { await store.refresh() }
        .sheet(isPresented: $adding) { AddShowsSheet() }
        .alert("Stop watching with \(store.name)?", isPresented: $stopping) {
            Button("Stop sharing", role: .destructive) { stop() }
            Button("Keep watching together", role: .cancel) {}
        } message: {
            Text("You both keep everything you've logged. You'll stop seeing each other's progress straight away.")
        }
        // They stopped, or you did.
        .onChange(of: store.isOn) { _, on in if !on { dismiss() } }
    }

    private func detail(_ show: PairShow) -> String {
        switch show.sharing {
        case .me: "Waiting for \(store.name) to say yes"
        case .them: "\(store.name) wants to share this"
        default: PairWords.finding(show.standing, store.name)
        }
    }

    private func set(_ show: PairShow, _ on: Bool) {
        saving[show.tvId] = on
        Task {
            do { try await store.share(show.tvId, on) } catch {
                Haptics.error()
                Feedback.failed("Couldn't change that. Try again.")
            }
            saving[show.tvId] = nil
        }
    }

    private func stop() {
        Task {
            do { try await store.leave() } catch {
                Haptics.error()
                Feedback.failed("Couldn't stop sharing. Check your connection and try again.")
            }
        }
    }
}

/// More of what you're watching, to offer them.
private struct AddShowsSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let store = PairStore.shared
    @State private var chosen: Set<String> = []
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        let already = Set(store.pair.shows.map(\.tvId)), shows = PairShow.mine(LibraryStore.shared.entries).filter { !already.contains($0.tvId) }
        TogetherSheet {
            SheetWords(title: "Share another show", detail: shows.isEmpty ? "You're sharing everything you're in the middle of." : "It starts once \(store.name) says yes too.", centred: false)
            VStack(spacing: 0) {
                ForEach(shows) { show in
                    ShareRow(show: show, detail: "Only in your diary", on: Binding { chosen.contains(show.tvId) } set: { on in
                        if on { chosen.insert(show.tvId) } else { chosen.remove(show.tvId) }
                    })
                }
            }
            .padding(.top, 14)
        } buttons: {
            ProblemLine(text: problem)
            if shows.isEmpty {
                Button("OK") { dismiss() }.buttonStyle(HousePillStyle(wide: true))
            } else {
                BusyButton(title: chosen.isEmpty ? "Choose at least one" : "Offer \(PairWords.shows(chosen.count))", busy: busy) { await offer() }
                    .disabled(chosen.isEmpty)
            }
        }
    }

    private func offer() async {
        guard !busy else { return }
        (busy, problem) = (true, nil)
        defer { busy = false }
        do {
            for id in chosen { try await store.share(id, true) }
            dismiss()
        } catch { problem = error.localizedDescription }
    }
}
