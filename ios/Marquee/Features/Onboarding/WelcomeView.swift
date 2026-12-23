import SwiftUI

/// The doors: a room to touch, one line, three ways in.
struct WelcomeView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.colorScheme) private var scheme
    let onEmail: () -> Void
    @State private var busy: Way?
    @State private var problem: String?

    private enum Way { case apple, google }

    var body: some View {
        let colours = RoomColours.of(scheme)
        VStack(spacing: 0) {
            Color.clear.overlay(alignment: .bottom) {
                AuditoriumView(lit: 0.33, interactive: true).padding(.horizontal, -34).frame(maxWidth: 560)
            }
            .frame(minHeight: 150)
            VStack(spacing: 10) {
                Text("Marquee").houseText(.display).accessibilityAddTraits(.isHeader)
                Text("Every film and show you watch, kept in one place.")
                    .houseText(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300)
                    .padding(.bottom, 14)
                if let problem {
                    Text(problem).houseText(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).transition(.opacity)
                }
                way(.apple, "Continue with Apple", back: scheme == .dark ? .white : colours.screen, words: scheme == .dark ? .black : .white) {
                    Image(systemName: "apple.logo").font(.title3.weight(.medium)).offset(y: -1)
                }
                way(.google, "Continue with Google", back: .white, words: Color(hex: 0x1F1F1F)) { GoogleGMark().frame(width: 20, height: 20) }
                Button(action: onEmail) { Text("Use email").houseText(.row).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }
                    .buttonStyle(PressableRowStyle())
                    .disabled(busy != nil)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 6)
        }
        .foregroundStyle(colours.ink)
        // Three buttons and a room share one screen, so the words stop growing here.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .background(colours.ground.ignoresSafeArea())
        .animation(MarqueeMotion.reduced, value: problem)
        .onAppear { Haptics.prepare() }
    }

    private func way(_ way: Way, _ title: String, back: Color, words: Color, @ViewBuilder mark: () -> some View) -> some View {
        Button { Task { await go(way) } } label: {
            ZStack {
                HStack(spacing: 10) {
                    mark()
                    Text(title).houseText(.row).lineLimit(1).minimumScaleFactor(0.7)
                }
                .opacity(busy == way ? 0 : 1)
                if busy == way { ProgressView().tint(words) }
            }
            .foregroundStyle(words)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(back, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressablePosterStyle())
        .disabled(busy != nil)
        .accessibilityLabel(title)
    }

    private func go(_ way: Way) async {
        busy = way
        problem = nil
        defer { busy = nil }
        do {
            switch way {
            case .apple: try await auth.signInWithApple(AppleAuth.signIn())
            case .google: try await auth.signInWithGoogle(idToken: GoogleAuth.signIn())
            }
        } catch {
            if AppleAuth.isCancellation(error) || GoogleAuth.isCancellation(error) { return }
            Haptics.error()
            problem = error.localizedDescription
        }
    }
}
