import SwiftUI

@main
struct MarqueeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var auth = AuthStore()
    @State private var preferences = AppPreferences()
    @Environment(\.scenePhase) private var phase
    /// The window itself holds the choice of day or night, so a dark bar can still turn the clock white by day.
    @State private var pinned = false

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(preferences)
                .environment(AppRouter.shared)
                .marqueeTheme()
                .preferredColorScheme(pinned ? nil : preferences.appearance.colorScheme)
                .onChange(of: preferences.appearance, initial: true) { pin() }
                .onAppear {
                    GoogleAuth.configure()
                    pin()
                }
                .onOpenURL { url in
                    if GoogleAuth.handle(url) { return }
                    if let link = DeepLink(url: url) { AppRouter.shared.open(link) }
                }
                .task { await Outbox.shared.watchSignal() }
                .onChange(of: phase) {
                    guard auth.isAuthenticated else { return }
                    if phase == .active {
                        Task { await Outbox.shared.flush() }
                        Task { await PairStore.shared.refresh() }
                    }
                    if phase == .background { Task { await HomeSurfaces.catchUp(alerts: preferences.episodeAlertsEnabled) } }
                }
                .onChange(of: auth.isAuthenticated) { _, isAuth in
                    TitleArt.shared.reset()
                    if isAuth {
                        Task { await Outbox.shared.flush() }
                        Task { await PairStore.shared.refresh() }
                        PushRegistration.syncIfAuthorized()
                    } else {
                        LogSheetHost.shared.current = nil
                        AppRouter.shared.reset()
                        LibraryStore.shared.reset()
                        PairStore.shared.reset()
                        StarterModel.shared.reset()
                        ImportModel.shared.reset()
                        HomeSurfaces.clear()
                        Task { await PosterColourStore.shared.clear() }
                    }
                }
        }
    }

    private func pin() {
        let style: UIUserInterfaceStyle = switch preferences.appearance.colorScheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        for window in windows { window.overrideUserInterfaceStyle = style }
        if !windows.isEmpty { pinned = true }
    }
}
