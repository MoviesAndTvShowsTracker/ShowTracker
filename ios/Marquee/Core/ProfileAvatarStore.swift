import UIKit

enum ProfileAvatarStore {
    /// Three times the biggest place it's shown, and a little over.
    private static let side: CGFloat = 512

    private static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("profile-avatar.jpg")
    }

    static func load() -> UIImage? {
        (try? Data(contentsOf: fileURL)).flatMap(shrink)
    }

    static func clear() { try? FileManager.default.removeItem(at: fileURL) }

    /// A camera photo is far bigger than any avatar, so only a small copy is ever drawn or kept.
    static func shrink(_ data: Data) -> UIImage? { ImageCache.decode(data, maxPixel: side) }

    static func save(_ image: UIImage) throws {
        guard let data = image.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: fileURL, options: .atomic)
    }
}
