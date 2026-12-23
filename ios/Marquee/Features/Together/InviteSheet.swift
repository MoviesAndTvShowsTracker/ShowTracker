import SwiftUI

/// Choose what to share, send it, and wait for a yes. Follows the invite as it goes.
struct InviteSheet: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthStore.self) private var auth
    private let store = PairStore.shared
    @State private var chosen: Set<String> = []
    @State private var name = ""
    @State private var typed = ""
    /// They have a code already.
    @State private var answering = false
    @State private var code: String?
    @State private var busy = false
    @State private var problem: String?

    private var shows: [PairShow] { PairShow.mine(LibraryStore.shared.entries) }
    private var needsName: Bool { (auth.profile?.firstName ?? auth.session?.firstName ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    private var unnamed: Bool { needsName && name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        if let code {
            AcceptSheet(code: code)
        } else if store.isOn {
            JoinedSheet()
        } else if store.pair.status == .waiting, let sent = store.pair.code {
            waiting(sent)
        } else if answering {
            typing
        } else {
            choosing
        }
    }

    // MARK: - Choosing

    private var choosing: some View {
        TogetherSheet {
            if shows.isEmpty {
                SheetWords(title: "Watch with someone", detail: "Watch the first episode of something, then come back and invite them to it. If they sent you a code, use it now.", centred: false)
            } else {
                SheetWords(title: "What will you share?", detail: "They'd see how far you are in these. The rest of your diary stays yours.", centred: false)
                ShowPicker(shows: shows, chosen: $chosen, detail: progress)
                if needsName {
                    HouseTextField(title: "Your first name, so they know it's you", text: $name, content: .givenName).padding(.top, 20)
                }
            }
        } buttons: {
            ProblemLine(text: problem)
            if shows.isEmpty {
                Button("Find a show") {
                    dismiss()
                    AppRouter.shared.open(.search)
                }
                .buttonStyle(HousePillStyle(wide: true))
            } else {
                BusyButton(title: chosen.isEmpty ? "Choose a show to invite someone" : "Invite someone to \(PairWords.shows(chosen.count))", busy: busy) {
                    await run { try await store.invite(shows.map(\.tvId).filter(chosen.contains), name: needsName ? name : nil) }
                }
                .disabled(chosen.isEmpty || unnamed)
            }
            TextButton(title: "I have a code") { (answering, problem) = (true, nil) }
        }
        .task { await LibraryStore.shared.refresh() }
    }

    private func progress(_ show: PairShow) -> String {
        let entry = LibraryStore.shared.entry(LibraryEntry.key(.tv, show.tvId)), watched = entry?.watched ?? 0
        let far = watched == 0 ? "Not started" : watched == 1 ? "1 episode in" : "\(watched) episodes in"
        guard let lists = entry?.lists, !lists.contains(.watching) else { return far }
        return lists.contains(.paused) ? "On hold, \(far.lowercased())" : "Finished"
    }

    // MARK: - Waiting for a yes

    private func waiting(_ code: String) -> some View {
        TogetherSheet {
            SeatPairHero(you: true, them: false)
            SheetWords(title: "One seat saved", detail: "Send them the invite. The code does the same job, once, for 24 hours.")
            CodeWords(code: code)
        } buttons: {
            ProblemLine(text: problem)
            ShareLink(item: AppConfig.apiBaseURL.appending(path: "with/\(code)"),
                      message: Text("Watch with me on Marquee. If the link doesn't open, the code is \(PairWords.code(code)).")) {
                Text("Send the invite")
            }
            .buttonStyle(HousePillStyle(wide: true))
            TextButton(title: "Take the invite back") { Task { await run { try await store.leave() } } }.disabled(busy)
        }
        // They may say yes while you're both on the couch.
        .task {
            while !Task.isCancelled, (try? await Task.sleep(for: .seconds(4))) != nil { await store.refresh() }
        }
    }

    // MARK: - A code someone read out

    private var typing: some View {
        TogetherSheet {
            SheetWords(title: "What's the code?", detail: "Six letters and numbers, from whoever you're watching with.", centred: false)
            HouseTextField(title: "Code", text: $typed, problem: problem, content: .oneTimeCode, keyboard: .asciiCapable, labelled: false, starts: true)
                .padding(.top, 18)
                .onChange(of: typed) { problem = nil }
        } buttons: {
            // At the largest sizes the keyboard covers the line under the field.
            if typeSize.isAccessibilitySize { ProblemLine(text: problem) }
            BusyButton(title: "Next", busy: false) {
                code = PairWords.cleanCode(typed)
                if code == nil { problem = "That isn't a full code. It looks like K7Q M2X." }
            }
            if problem == nil || !typeSize.isAccessibilitySize {
                TextButton(title: "Invite someone instead") { (answering, problem) = (false, nil) }
            }
        }
    }

    private func run(_ work: () async throws -> Void) async {
        guard !busy else { return }
        (busy, problem) = (true, nil)
        defer { busy = false }
        do { try await work(); if needsName { try? await auth.refreshProfile() } } catch { problem = error.localizedDescription }
    }
}

/// The code, large enough to read across a room.
private struct CodeWords: View {
    @Environment(\.marqueeTheme) private var theme
    let code: String

    var body: some View {
        Text(PairWords.code(code))
            .houseText(.display)
            .foregroundStyle(theme.fill)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .accessibilityLabel("The code is \(code.map(String.init).joined(separator: " "))")
            .accessibilityIdentifier("pair-code")
    }
}

/// Both seats taken.
struct JoinedSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TogetherMode.key) private var together = false
    private let store = PairStore.shared

    var body: some View {
        TogetherSheet {
            SeatPairHero(you: true, them: true)
            SheetWords(title: "You're watching with \(store.name)", detail: "\(PairWords.shows(store.shared.count)) together. Start with what fits tonight.")
        } buttons: {
            Button("What fits you both") {
                dismiss()
                AppRouter.shared.open(.home)
            }
            .buttonStyle(HousePillStyle(wide: true))
        }
        .onAppear { together = true }
    }
}

/// Home is picking for the two of you.
enum TogetherMode { static let key = "home.together" }
