import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Page titles the system draws, in our type.
        let bar = UINavigationBar.appearance()
        let large = UIFont(name: HouseText.title.fontName(bold: false), size: HouseText.title.size)!
        let small = UIFont(name: HouseText.row.fontName(bold: true), size: HouseText.row.size)!
        // The system starts its title 4 points left of our margin.
        let indent = NSMutableParagraphStyle()
        indent.firstLineHeadIndent = 4
        bar.largeTitleTextAttributes = [.paragraphStyle: indent, .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large), .kern: HouseText.title.size * HouseText.title.tracking]
        bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: small, maximumPointSize: 22)]
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            PushRegistration.didRegister(deviceToken: deviceToken)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        #if DEBUG
        print("APNs registration failed: \(error.localizedDescription)")
        #endif
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// A new-episode alert opens its show.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let link = DeepLink(alert: response.notification.request.content.userInfo)
        // The system calls this on the main thread and wants its answer there too.
        MainActor.assumeIsolated {
            if let link { AppRouter.shared.open(link) }
        }
        completionHandler()
    }
}
