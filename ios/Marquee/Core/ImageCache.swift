import ImageIO
import SwiftUI
import UIKit

/// Loads posters shrunk and unpacked off the main thread, so drawing one costs nothing while scrolling.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()

    /// One download, shared by everyone who asked for it.
    private struct Flight {
        let id = UUID()
        let task: Task<UIImage?, Never>
        var waiting: Int
    }

    // NSCache locks itself; `lock` guards everything else.
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession
    private let lock = NSLock()
    private var flights: [String: Flight] = [:]
    private var prefetches: [String: Task<Void, Never>] = [:]

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.urlCache = URLCache(
                memoryCapacity: 0,
                diskCapacity: 300 * 1024 * 1024,
                diskPath: "marquee.image-cache"
            )
            config.requestCachePolicy = .returnCacheDataElseLoad
            self.session = URLSession(configuration: config)
        }
        memory.totalCostLimit = 96 * 1024 * 1024
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: nil
        ) { [memory] _ in memory.removeAllObjects() }
    }

    private static func key(_ url: URL, _ maxPixel: CGFloat?) -> String {
        "\(Int(maxPixel ?? 0))|\(url.absoluteString)"
    }

    /// Already in memory, or nil. Safe to call while drawing.
    func cached(_ url: URL, maxPixel: CGFloat? = nil) -> UIImage? {
        memory.object(forKey: Self.key(url, maxPixel) as NSString)
    }

    /// `maxPixel` is the longest side wanted; nil keeps the picture's own size.
    func image(for url: URL, maxPixel: CGFloat? = nil) async -> UIImage? {
        if let hit = cached(url, maxPixel: maxPixel) { return hit }
        let key = Self.key(url, maxPixel)
        let (id, task) = join(key, url: url, maxPixel: maxPixel)
        return await withTaskCancellationHandler {
            let image = await task.value
            leave(key, id: id, cancelled: false)
            return image
        } onCancel: {
            leave(key, id: id, cancelled: true)
        }
    }

    func prefetch(_ urls: [URL], maxPixel: CGFloat) {
        for url in urls where cached(url, maxPixel: maxPixel) == nil {
            let key = Self.key(url, maxPixel)
            lock.withLock {
                guard prefetches[key] == nil else { return }
                prefetches[key] = Task(priority: .utility) { [weak self] in
                    _ = await self?.image(for: url, maxPixel: maxPixel)
                    self?.endPrefetch(key)
                }
            }
        }
    }

    func cancelPrefetch(_ urls: [URL], maxPixel: CGFloat) {
        for url in urls {
            let key = Self.key(url, maxPixel)
            lock.withLock { prefetches.removeValue(forKey: key) }?.cancel()
        }
    }

    func clear() {
        memory.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    // MARK: - Shared downloads

    private func endPrefetch(_ key: String) {
        _ = lock.withLock { prefetches.removeValue(forKey: key) }
    }

    private func join(_ key: String, url: URL, maxPixel: CGFloat?) -> (UUID, Task<UIImage?, Never>) {
        lock.withLock {
            if var flight = flights[key] {
                flight.waiting += 1
                flights[key] = flight
                return (flight.id, flight.task)
            }
            let task = Task.detached(priority: .userInitiated) { [session, memory] () -> UIImage? in
                guard let (data, response) = try? await session.data(from: url),
                      (response as? HTTPURLResponse)?.statusCode ?? 200 == 200,
                      !Task.isCancelled,
                      let image = Self.decode(data, maxPixel: maxPixel) else { return nil }
                memory.setObject(image, forKey: key as NSString, cost: Self.cost(image))
                return image
            }
            let flight = Flight(task: task, waiting: 1)
            flights[key] = flight
            return (flight.id, task)
        }
    }

    /// The last one to walk away from an unfinished download stops it.
    private func leave(_ key: String, id: UUID, cancelled: Bool) {
        lock.withLock {
            guard var flight = flights[key], flight.id == id else { return }
            flight.waiting -= 1
            if !cancelled || flight.waiting <= 0 {
                flights[key] = nil
                if cancelled { flight.task.cancel() }
            } else {
                flights[key] = flight
            }
        }
    }

    // MARK: - Decoding

    private static func decode(_ data: Data, maxPixel: CGFloat?) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let image: CGImage?
        if let maxPixel {
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            ] as CFDictionary)
        } else {
            image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }
        return image.map { UIImage(cgImage: $0) }
    }

    private static func cost(_ image: UIImage) -> Int {
        image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
    }
}
