import UIKit

/// Keeps what lives outside the app in step with Home: the widgets and the morning alerts.
@MainActor
enum HomeSurfaces {
    static func update(_ feed: HomeFeed, alerts: Bool) async {
        let owner = APIClient.shared.owner
        await updateWidgets(feed)
        // Signed out while the widget's picture loaded.
        guard owner == APIClient.shared.owner else { return }
        await EpisodeAlertScheduler.refresh(feed.thisWeek, enabled: alerts)
    }

    static func updateWidgets(_ feed: HomeFeed) async {
        let store = WidgetSnapshotStore.shared
        let snapshot = WidgetSnapshot(feed: feed)
        store.save(snapshot)
        guard let show = snapshot.upNext, store.picture(for: show.tvId) == nil else { return }
        let path = await TitleArt.shared.path(for: .show(show.tvId))
        let poster = feed.upNext.first { $0.track.tvId == String(show.tvId) }?.track.posterPath
        guard let url = path.flatMap({ AppConfig.backdropURL(path: $0, size: "w780") }) ?? AppConfig.posterURL(path: poster),
              let picture = await ImageCache.shared.image(for: url, maxPixel: 780)?.jpegData(compressionQuality: 0.8),
              // Signed out, or on to another show, while it loaded.
              store.load()?.upNext?.tvId == show.tvId else { return }
        store.savePicture(picture, for: show.tvId)
    }

    /// On the way out: something was logged since Home last loaded, and the widgets don't know.
    static func catchUp(alerts: Bool) async {
        guard Freshness.shared.isStale("home", window: .infinity) else { return }
        let work = Task {
            guard let feed = try? await HomeService.load(), !Task.isCancelled else { return }
            HomeService.store(feed)
            await update(feed, alerts: alerts)
        }
        // iOS closes an app that's still busy when its time is up, so stop first.
        var pass = UIBackgroundTaskIdentifier.invalid
        func finish() {
            guard pass != .invalid else { return }
            UIApplication.shared.endBackgroundTask(pass)
            pass = .invalid
        }
        pass = UIApplication.shared.beginBackgroundTask {
            work.cancel()
            finish()
        }
        await work.value
        finish()
    }

    static func clear() {
        WidgetSnapshotStore.shared.clear()
        Task { await EpisodeAlertScheduler.refresh([], enabled: false) }
    }
}

extension WidgetSnapshot {
    init(feed: HomeFeed, now: Date = .now, calendar: Calendar = .house) {
        let watchable = feed.upNext.first { HomeFeedLogic.trailing(for: $0, today: now, calendar: calendar) == .mark }
        upNext = watchable.flatMap { item in
            guard let id = Int(item.track.tvId), let next = ShowProgress.from(track: item.track).next else { return nil }
            return UpNext(tvId: id, title: item.track.tvTitle ?? "Your show", line: next.line)
        }
        let byDay = Dictionary(grouping: feed.thisWeek) { String($0.airDate.prefix(10)) }
        week = byDay.keys.sorted().compactMap { key in
            guard let all = byDay[key], let first = all.first else { return nil }
            let same = all.filter { $0.tvId == first.tvId }
            let count = max(same.count, first.dayCount ?? 1)
            return Day(key: key, show: first.title, line: count > 1 ? "\(count) episodes" : "S\(first.season) E\(first.episode)",
                       others: Set(all.map(\.tvId)).count - 1)
        }
        watched = feed.recap.map { Watched(minutes: $0.totalMinsThisWeek ?? 0, films: $0.filmsThisWeek ?? 0, episodes: $0.episodesThisWeek ?? 0) }
        streak = feed.recap?.streak ?? 0
        updatedAt = now
    }
}
