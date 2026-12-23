import SwiftUI

@main
struct MarqueeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var auth = AuthStore()
    @State private var preferences = AppPreferences()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(auth)
                .environment(preferences)
                .environment(AppRouter.shared)
                .marqueeTheme()
                .preferredColorScheme(preferences.appearance.colorScheme)
                .onAppear { GoogleAuth.configure() }
                .onOpenURL { url in
                    if GoogleAuth.handle(url) { return }
                    if let link = DeepLink(url: url) { AppRouter.shared.open(link) }
                }
                .task { await Outbox.shared.watchSignal() }
                .onChange(of: phase) {
                    guard auth.isAuthenticated else { return }
                    if phase == .active { Task { await Outbox.shared.flush() } }
                    if phase == .background { Task { await HomeSurfaces.catchUp(alerts: preferences.episodeAlertsEnabled) } }
                }
                .onChange(of: auth.isAuthenticated) { _, isAuth in
                    TitleArt.shared.reset()
                    if isAuth {
                        Task { await Outbox.shared.flush() }
                        PushRegistration.syncIfAuthorized()
                    } else {
                        LogSheetHost.shared.current = nil
                        AppRouter.shared.reset()
                        LibraryStore.shared.reset()
                        StarterModel.shared.reset()
                        ImportModel.shared.reset()
                        HomeSurfaces.clear()
                        Task { await PosterColourStore.shared.clear() }
                    }
                }
        }
    }
}
