import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.requestReview) private var requestReview
    @State private var signingOut = false
    @State private var deleting: DeleteStep?
    @State private var busy = false
    @State private var problem: String?

    /// Asked twice, because it can't be undone.
    private enum DeleteStep { case first, second }

    @State private var importing = false
    @Environment(\.openURL) private var openURL
    @State private var unsent = 0
    @State private var unsaved = 0
    @State private var alertsBlocked = false

    var body: some View {
        @Bindable var preferences = preferences
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Look and feel").houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    HouseSegments(selection: $preferences.appearance, options: [.light, .dark, .system].map { ($0, $0.title) })
                    Toggle(isOn: $preferences.hapticsEnabled) { SettingsRow("Haptics", "hand.tap", leads: false).padding(.horizontal, -16) }
                        .padding(.horizontal, 16)
                        .background(theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                if unsaved > 0 {
                    SettingsGroup(title: "Needs a look") {
                        NavigationLink { UnsavedView() } label: { SettingsRow("Not saved yet", "exclamationmark.arrow.circlepath", value: "\(unsaved)") }
                    }
                }
                SettingsGroup(title: "Watching") {
                    NavigationLink { StreamingSettingsView() } label: {
                        SettingsRow("Your streaming services", "play.tv", value: preferences.preferredProviderIds.isEmpty ? "None" : "\(preferences.preferredProviderIds.count)")
                    }
                    Toggle(isOn: $preferences.episodeAlertsEnabled) {
                        VStack(alignment: .leading, spacing: 0) {
                            SettingsRow("New episode alerts", "bell", leads: false).padding(.horizontal, -16)
                            Text("9 in the morning, on days one of your shows is on.")
                                .houseText(.caption).foregroundStyle(theme.muted).padding(.leading, 38).padding(.bottom, 12)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                SettingsGroup(title: "Your diary") {
                    Button { importing = true } label: { SettingsRow("Bring your history", "square.and.arrow.down") }
                    NavigationLink { ExportDiaryView() } label: { SettingsRow("Export everything", "square.and.arrow.up") }
                    Button {
                        preferences.clearSearchHistory()
                        ImageCache.shared.clear()
                        Haptics.seat()
                        Feedback.done("Searches and saved pictures cleared")
                    } label: { SettingsRow("Clear searches and saved pictures", "clock.arrow.circlepath", leads: false) }
                }
                SettingsGroup(title: "Account") {
                    NavigationLink { EditProfileView() } label: { SettingsRow("Name, photo and email", "person") }
                    NavigationLink { ChangePasswordView() } label: { SettingsRow("Password", "lock") }
                }
                SettingsGroup(title: "Marquee") {
                    Link(destination: AppConfig.feedbackEmail) { SettingsRow("Send feedback", "heart") }
                    Button { requestReview() } label: { SettingsRow("Rate Marquee", "star", leads: false) }
                    Link(destination: AppConfig.privacyURL) { SettingsRow("Privacy", "hand.raised") }
                    Link(destination: AppConfig.termsURL) { SettingsRow("Terms", "doc.text") }
                    NavigationLink { CreditsView() } label: { SettingsRow("Credits", "film") }
                }
                VStack(spacing: 4) {
                    Button { Task { await askToSignOut() } } label: { Text("Sign out").frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle()) }
                    Button { deleting = .first } label: {
                        Group { if busy { ProgressView() } else { Text("Delete account") } }
                            .foregroundStyle(theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .contentShape(Rectangle())
                    }
                    .disabled(busy)
                    if let problem { Text(problem).houseText(.caption).multilineTextAlignment(.center) }
                    Text("Version \(version)").houseText(.small).foregroundStyle(theme.muted).padding(.top, 14)
                }
                .houseText(.row)
                .foregroundStyle(theme.ink)
            }
            .buttonStyle(PressableRowStyle())
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .tint(theme.seat)
        .background(theme.ground)
        .onAppear { Task { unsaved = await Outbox.shared.unsaved.count } }
        .fullScreenCover(isPresented: $importing) { ImportView() }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: preferences.hapticsEnabled) { if preferences.hapticsEnabled { Haptics.thud() } }
        .onChange(of: preferences.appearance) { Haptics.seat() }
        .onChange(of: preferences.episodeAlertsEnabled) { _, on in
            Haptics.seat()
            Task {
                guard on else { return await EpisodeAlertScheduler.refresh([], enabled: false) }
                guard await !PushRegistration.turnOnAlerts() else { return }
                preferences.episodeAlertsEnabled = false
                alertsBlocked = true
            }
        }
        .alert("Alerts are off for Marquee", isPresented: $alertsBlocked) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Allow notifications in your phone's Settings, then turn this on.")
        }
        .alert("Sign out?", isPresented: $signingOut) {
            Button(unsent > 0 ? "Sign out anyway" : "Sign out", role: unsent > 0 ? .destructive : nil) { Task { await auth.signOut() } }
            Button("Stay", role: .cancel) {}
        } message: {
            Text(unsent == 0 ? "Your diary stays safe in your account." : "\(unsent == 1 ? "One change hasn't" : "\(unsent) changes haven't") synced yet. Get online first, or \(unsent == 1 ? "it's" : "they're") lost.")
        }
        .alert("Delete your account?", isPresented: asking(.first)) {
            Button("Continue", role: .destructive) { Task { deleting = .second } }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Every film, episode, rating and note goes with it. You can export everything first.")
        }
        .alert("Are you sure?", isPresented: asking(.second)) {
            Button("Delete for good", role: .destructive) { Task { await deleteAccount() } }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    private func asking(_ step: DeleteStep) -> Binding<Bool> {
        Binding { deleting == step } set: { if !$0, deleting == step { deleting = nil } }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "1.0") (\(info?["CFBundleVersion"] ?? "1"))"
    }

    private func askToSignOut() async {
        await Outbox.shared.flush()
        unsent = await Outbox.shared.waiting + Outbox.shared.unsaved.count
        signingOut = true
    }

    private func deleteAccount() async {
        busy = true
        problem = nil
        defer { busy = false }
        do { try await auth.deleteAccount() } catch { problem = "Your account wasn't deleted. \(error.localizedDescription)" }
    }
}
