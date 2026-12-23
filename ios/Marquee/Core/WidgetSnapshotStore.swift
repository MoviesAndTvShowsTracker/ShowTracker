import Foundation
import WidgetKit

/// The file the app leaves for the widgets, and the one picture beside it.
struct WidgetSnapshotStore: Sendable {
    static let shared = WidgetSnapshotStore(
        folder: (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.jimil.marquee") ?? .temporaryDirectory)
            .appending(path: "widget"),
        reload: { WidgetCenter.shared.reloadAllTimelines() }
    )

    let folder: URL
    let reload: @Sendable () -> Void

    private var file: URL { folder.appending(path: "snapshot.json") }
    private func picture(_ tvId: Int) -> URL { folder.appending(path: "show-\(tvId).jpg") }

    func load() -> WidgetSnapshot? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    /// Redraws the widgets only when something on them changed: iOS allows so many a day.
    func save(_ snapshot: WidgetSnapshot) {
        if let old = load(), old.looksLike(snapshot) { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        write(data, to: file)
    }

    func picture(for tvId: Int) -> Data? { try? Data(contentsOf: picture(tvId)) }

    /// Keeps this one and drops the last show's.
    func savePicture(_ data: Data, for tvId: Int) {
        for old in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where old.pathExtension == "jpg" {
            try? FileManager.default.removeItem(at: old)
        }
        write(data, to: picture(tvId))
    }

    func clear() {
        try? FileManager.default.removeItem(at: folder)
        reload()
    }

    private func write(_ data: Data, to url: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Readable on the Lock Screen, where the widget may be drawn.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        reload()
    }
}
