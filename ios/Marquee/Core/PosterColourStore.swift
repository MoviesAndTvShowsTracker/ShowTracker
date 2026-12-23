import CoreGraphics
import Foundation
import ImageIO

/// Works out each poster's colour once, on the phone, and keeps the answers in one file.
actor PosterColourStore {
    static let shared = PosterColourStore()

    private var known: [String: UInt32]
    private let file: URL
    private let session: URLSession
    private static let atOnce = 4
    private var clears = 0

    init(file: URL = URL.cachesDirectory.appending(path: "poster-colours.json"), session: URLSession = .shared) {
        self.file = file
        self.session = session
        known = (try? JSONDecoder().decode([String: UInt32].self, from: Data(contentsOf: file))) ?? [:]
    }

    /// The list says what's in someone's library, so it goes when they do.
    func clear() {
        clears += 1
        known = [:]
        try? FileManager.default.removeItem(at: file)
    }

    /// Colours for these posters. Ones that can't be downloaded are left out and tried again next time.
    func colours(for paths: [String]) async -> [String: UInt32] {
        var waiting = Set(paths).filter { known[$0] == nil }.makeIterator()
        var found = 0
        let before = clears
        await withTaskGroup(of: (String, UInt32?).self) { group in
            let session = session
            func next() {
                guard !Task.isCancelled, let path = waiting.next() else { return }
                group.addTask { (path, await Self.read(path, session)) }
            }
            for _ in 0..<Self.atOnce { next() }
            for await (path, colour) in group {
                if let colour, before == clears {
                    known[path] = colour
                    found += 1
                }
                next()
            }
        }
        if found > 0, before == clears { try? JSONEncoder().encode(known).write(to: file, options: .atomic) }
        return known
    }

    private static func read(_ path: String, _ session: URLSession) async -> UInt32? {
        guard let url = AppConfig.posterURL(path: path, size: "w92"),
              let (data, _) = try? await session.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return PosterColour.dominant(image)
    }
}
