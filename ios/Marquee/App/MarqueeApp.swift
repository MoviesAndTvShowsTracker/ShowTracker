import SwiftUI

@main
struct MarqueeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var auth = AuthStore()
    @State private var preferences = AppPreferences()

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
                .onChange(of: auth.isAuthenticated) { _, isAuth in
                    if isAuth {
                        PushRegistration.syncIfAuthorized()
                    } else {
                        AppRouter.shared.reset()
                        LibraryStore.shared.reset()
                        StarterModel.shared.reset()
                        ImportModel.shared.reset()
                    }
                }
        }
    }
}
