import SwiftUI

/// What's been typed so far. It outlives every screen, so going back never loses a letter.
@MainActor
@Observable
final class AuthDraft {
    var email = ""
    var password = ""
    var isNew = false
}

struct AuthFlowView: View {
    enum Step: Hashable { case email, password, forgot }

    @State private var draft = AuthDraft()
    @State private var path: [Step] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView { path = [.email] }
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .email: EmailStep(draft: draft) { path.append(.password) }
                    case .password: PasswordStep(draft: draft) { path.append(.forgot) }
                    case .forgot: ForgotStep(draft: draft) { path = [.email, .password] }
                    }
                }
        }
    }
}

/// One question, its answer, and one button above the keyboard.
struct AuthQuestion<Field: View, Extra: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let button: String
    let busy: Bool
    let ready: Bool
    let action: () -> Void
    @ViewBuilder let field: Field
    @ViewBuilder let extra: Extra

    var body: some View {
        let colours = RoomColours.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).houseText(.title).foregroundStyle(colours.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                field
                extra
            }
            .frame(maxWidth: 440, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: action) {
                ZStack {
                    Text(button).opacity(busy ? 0 : 1)
                    if busy { ProgressView().tint(MarqueeTheme.resolve(colorScheme: scheme).onFill) }
                }
            }
            .buttonStyle(HousePillStyle(wide: true))
            .disabled(busy || !ready)
            .frame(maxWidth: 440)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .onSubmit { if ready, !busy { action() } }
        .background(colours.ground.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A quiet line of text that does something.
struct AuthLink: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        (self.title, self.action) = (title, action)
    }

    var body: some View {
        Button(action: action) {
            Text(title).houseText(.row).underline().foregroundStyle(RoomColours.of(scheme).ink).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
    }
}

private struct EmailStep: View {
    @Bindable var draft: AuthDraft
    let next: () -> Void
    @State private var problem: String?

    var body: some View {
        AuthQuestion(title: draft.isNew ? "Which email should we use?" : "What's your email?", button: "Next", busy: false, ready: !draft.email.isEmpty) {
            // Caught here, so nobody waits on the server to hear about a missing @.
            if AuthCheck.looksLikeEmail(draft.email) { next() } else { problem = "That doesn't look like an email. Check for a typo." }
        } field: {
            HouseTextField(title: "Email", text: $draft.email, problem: problem, content: .username, keyboard: .emailAddress, labelled: false, starts: true, onAuditorium: true)
        } extra: {
            AuthLink(draft.isNew ? "I already have an account" : "I'm new here") { draft.isNew.toggle() }
        }
        .onChange(of: draft.email) { problem = nil }
    }
}

private struct PasswordStep: View {
    @Environment(AuthStore.self) private var auth
    @Bindable var draft: AuthDraft
    let forgot: () -> Void
    @State private var busy = false
    @State private var problem: String?
    @State private var taken = false

    var body: some View {
        AuthQuestion(title: draft.isNew ? "Pick a password" : "Your password", button: draft.isNew ? "Make my account" : "Sign in", busy: busy,
                     ready: draft.isNew ? draft.password.count >= 6 : !draft.password.isEmpty) {
            Task { await go() }
        } field: {
            // Both together, so the phone can fill in and save the pair.
            Text(draft.email).houseText(.body).background {
                TextField("", text: $draft.email).textContentType(.username).opacity(0.01).allowsHitTesting(false).accessibilityHidden(true)
            }
            HouseTextField(title: draft.isNew ? "6 characters or more" : "Password", text: $draft.password, secure: true, problem: problem,
                           content: draft.isNew ? .newPassword : .password, labelled: draft.isNew, starts: true, onAuditorium: true)
        } extra: {
            if taken { AuthLink("Sign in instead") { draft.isNew = false; taken = false; problem = nil } }
            if !draft.isNew { AuthLink("Forgot password?", action: forgot) }
        }
        .onChange(of: draft.password) { problem = nil }
    }

    private func go() async {
        busy = true
        problem = nil
        taken = false
        defer { busy = false }
        do {
            if draft.isNew {
                try await auth.signUp(email: draft.email, password: draft.password)
            } else {
                try await auth.signIn(email: draft.email, password: draft.password)
            }
        } catch {
            Haptics.error()
            taken = draft.isNew && AuthCheck.isTaken(error)
            problem = AuthCheck.words(for: error, isNew: draft.isNew)
        }
    }
}

private struct ForgotStep: View {
    @Environment(AuthStore.self) private var auth
    @Bindable var draft: AuthDraft
    let back: () -> Void
    @State private var busy = false
    @State private var sent = false
    @State private var problem: String?

    var body: some View {
        AuthQuestion(title: sent ? "Check your email" : "We'll send you a link", button: sent ? "Back to sign in" : "Send the link", busy: busy, ready: !draft.email.isEmpty) {
            if sent { back() } else { Task { await send() } }
        } field: {
            if sent {
                Text("If \(draft.email) has an account, a link to pick a new password is on its way.").houseText(.body)
            } else {
                HouseTextField(title: "Email", text: $draft.email, problem: problem, content: .username, keyboard: .emailAddress, labelled: false, starts: true, onAuditorium: true)
            }
        } extra: {
            EmptyView()
        }
        .onChange(of: draft.email) { problem = nil }
    }

    private func send() async {
        guard AuthCheck.looksLikeEmail(draft.email) else { problem = "That doesn't look like an email. Check for a typo."; return }
        busy = true
        defer { busy = false }
        do {
            try await auth.forgotPassword(email: draft.email)
            Haptics.seat()
            draft.isNew = false
            sent = true
        } catch {
            Haptics.error()
            problem = error.localizedDescription
        }
    }
}
