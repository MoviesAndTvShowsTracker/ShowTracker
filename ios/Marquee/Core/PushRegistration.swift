import Foundation
import UIKit
import UserNotifications

@MainActor
enum PushRegistration {
    /// What the server was last told, so each launch doesn't tell it again.
    private static let sentKey = "marquee.apns.sent"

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
                // iOS answers with the token, and that's what gets sent.
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    static func didRegister(deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        Task { await upload(token: token) }
    }

    private static func upload(token: String) async {
        struct Body: Encodable {
            let token: String
            let platform: String
            let appVersion: String
        }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard let owner = APIClient.shared.owner else { return }
        let sent = "\(owner)|\(version)|\(token)", defaults = UserDefaults.standard
        guard defaults.string(forKey: sentKey) != sent else { return }
        let answer: SuccessMessage? = try? await APIClient.shared.post(
            "/api/devices/register",
            body: Body(token: token, platform: "ios", appVersion: version)
        )
        if answer != nil { defaults.set(sent, forKey: sentKey) }
    }
}
