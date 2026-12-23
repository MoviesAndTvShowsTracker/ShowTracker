import CryptoKit
import Foundation

/// Saved copies of what each screen last showed: one file per screen, in a folder per account.
enum ResponseCache {
    /// Writes happen here, off the main thread. Reads wait their turn, so they see the latest write.
    private static let queue = DispatchQueue(label: "marquee.response-cache", qos: .userInitiated)
    nonisolated(unsafe) private static var account = "signed-out"
    nonisolated(unsafe) private static var clearedOldEntries = false

    /// Whose copies to use. Call on sign-in, restore and sign-out.
    static func use(userId: String?) {
        queue.sync { account = userId ?? "signed-out" }
        queue.async {
            guard !clearedOldEntries else { return }
            clearedOldEntries = true
            removeOldEntries()
        }
    }

    static func store<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        queue.async {
            let file = file(for: key)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }

    static func load<T: Decodable>(_ type: T.Type, key: String, maxAge: TimeInterval = 60 * 60 * 24 * 7) -> T? {
        let saved: (file: URL, data: Data)? = queue.sync {
            let file = file(for: key)
            guard let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  Date().timeIntervalSince(written) <= maxAge,
                  let data = try? Data(contentsOf: file) else { return nil }
            return (file, data)
        }
        guard let saved else { return nil }
        if let value = try? JSONDecoder().decode(type, from: saved.data) { return value }
        // Damaged, or from an older version of the app.
        queue.sync { try? FileManager.default.removeItem(at: saved.file) }
        return nil
    }

    /// Wipes this account's copies.
    static func clearAll() {
        queue.sync { try? FileManager.default.removeItem(at: folder) }
    }

    static func clear(_ key: String) {
        queue.sync { try? FileManager.default.removeItem(at: file(for: key)) }
    }

    static func fileURL(for key: String) -> URL { queue.sync { file(for: key) } }

    /// Copies used to sit in the settings store, which loads in full at every launch.
    static func removeOldEntries() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("marquee.cache.") {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: - Files (call on `queue`)

    private static var folder: URL {
        URL.cachesDirectory.appending(path: "marquee").appending(path: fileName(account))
    }

    private static func file(for key: String) -> URL {
        folder.appending(path: fileName(key) + ".json")
    }

    /// Keys hold slashes and colons, so files are named by a hash.
    private static func fileName(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}
