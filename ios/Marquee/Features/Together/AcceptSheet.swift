import SwiftUI

/// Someone saved you a seat: what you'd each see, and a yes or a not now.
struct AcceptSheet: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    private let store = PairStore.shared
    let code: String
    @State private var offer: PairPreview?
    @State private var problem: String?
    @State private var name = ""
    @State private var busy = false
    @State private var joined = false

    private var needsName: Bool { (auth.profile?.firstName ?? auth.session?.firstName ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        if joined {
            JoinedSheet()
        } else if let offer {
            TogetherSheet {
                SeatPairHero(you: false, them: true)
                SheetWords(title: "\(offer.name) saved you a seat", detail: Self.terms(offer.shows.count))
                VStack(spacing: 0) {
                    ForEach(offer.shows) { show in
                        TitleLine(title: show.route, name: show.title, posterPath: show.poster, detail: Self.mine(show))
                            .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
                    }
                }
                .padding(.top, 14)
                Text("Your notes, the days you watched and everything else stay yours. You can stop any time.")
                    .houseText(.caption).foregroundStyle(theme.muted).padding(.top, 14)
                if needsName {
                    HouseTextField(title: "Your first name, so they know it's you", text: $name, content: .givenName).padding(.top, 20)
                }
            } buttons: {
                ProblemLine(text: problem)
                BusyButton(title: "Take the seat", busy: busy) { await take() }
                    .disabled(needsName && name.trimmingCharacters(in: .whitespaces).isEmpty)
                TextButton(title: "Not now") { dismiss() }
            }
        } else {
            TogetherSheet {
                SeatPairHero(you: false, them: false)
                SheetWords(title: problem == nil ? "Finding your seat" : "That didn't work", detail: problem ?? "One moment.")
            } buttons: {
                if problem != nil { Button("OK") { dismiss() }.buttonStyle(HousePillStyle(wide: true)) }
            }
            .task { await look() }
        }
    }

    static func terms(_ count: Int) -> String {
        "You'd each see how far the other is in \(count == 1 ? "this show" : "these \(count) shows"), and their ratings once you've watched. Either of you can log an episode for you both."
    }

    /// Where you are in it already, if anywhere.
    private static func mine(_ show: PairShow) -> String {
        guard let watched = LibraryStore.shared.entry(LibraryEntry.key(.tv, show.tvId))?.watched, watched > 0 else { return "New to you" }
        return watched == 1 ? "You're 1 episode in" : "You're \(watched) episodes in"
    }

    private func look() async {
        do { offer = try await store.preview(code) } catch { problem = error.localizedDescription }
    }

    private func take() async {
        guard !busy else { return }
        (busy, problem) = (true, nil)
        defer { busy = false }
        do {
            try await store.accept(code, name: needsName ? name : nil)
            joined = true
            if needsName { try? await auth.refreshProfile() }
        } catch { problem = error.localizedDescription }
    }
}
