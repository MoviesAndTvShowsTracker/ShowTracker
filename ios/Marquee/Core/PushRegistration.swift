import Foundation
import UIKit
import UserNotifications

@MainActor
enum PushRegistration {
    private static let tokenKey = "marquee.apns.token"

    /// Explicit opt-in (e.g. Settings). Avoid calling from Home onAppear.
    /// False when iOS won't allow alerts: that can only be changed in the phone's Settings.
    static func turnOnAlerts() async -> Bool {
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) == true else { return false }
        UIApplication.shared.registerForRemoteNotifications()
        await EpisodeAlertScheduler.refresh(HomeService.cached()?.thisWeek ?? [], enabled: true)
        return true
    }

    static func syncIfAuthorized() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
                syncIfNeeded()
            }
        }
    }

    static func didRegister(deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        UserDefaults.standard.set(token, forKey: tokenKey)
        Task { await upload(token: token) }
    }

    static func syncIfNeeded() {
        guard let token = UserDefaults.standard.string(forKey: tokenKey), !token.isEmpty else { return }
        Task { await upload(token: token) }
    }

    private static func upload(token: String) async {
        struct Body: Encodable {
            let token: String
            let platform: String
            let appVersion: String
        }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        _ = try? await APIClient.shared.post(
            "/api/devices/register",
            body: Body(token: token, platform: "ios", appVersion: version)
        ) as SuccessMessage
    }
}
