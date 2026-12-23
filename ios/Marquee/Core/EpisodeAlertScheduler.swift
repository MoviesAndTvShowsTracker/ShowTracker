import Foundation
import UserNotifications

/// Alerts at 9 in the morning, on days one of your shows is on. Set on the phone, so they need no server.
enum EpisodeAlertScheduler {
    private static let prefix = "marquee.episode."

    static func words(for episode: AgendaEpisode) -> (title: String, body: String) {
        let count = episode.dayCount ?? 1
        return (episode.title, count > 1
            ? "\(count) episodes of season \(episode.season) land today."
            : "S\(episode.season) E\(episode.episode) lands today.")
    }

    static func refresh(_ episodes: [AgendaEpisode], enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)

        guard enabled, [.authorized, .provisional].contains(await center.notificationSettings().authorizationStatus) else { return }

        let calendar = Calendar.current
        for episode in episodes.filter({ $0.kind == "airing" }).prefix(20) {
            guard let day = HomeFeedLogic.day(episode.airDate, calendar),
                  let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day), fire > .now else { continue }
            let content = UNMutableNotificationContent()
            (content.title, content.body) = words(for: episode)
            content.sound = .default
            content.userInfo = ["tvId": episode.tvId]
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false
            )
            try? await center.add(UNNotificationRequest(identifier: prefix + episode.id, content: content, trigger: trigger))
        }
    }
}
