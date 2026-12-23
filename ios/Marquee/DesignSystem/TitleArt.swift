import SwiftUI

/// Finds the wide picture for a show or film, and remembers it.
@MainActor
final class TitleArt {
    static let shared = TitleArt()

    private lazy var paths = Self.saved()
    private static let cacheKey = "title.art.v1"

    private init() {}

    private static func saved() -> [String: String] { ResponseCache.load([String: String].self, key: cacheKey) ?? [:] }

    /// The list says what someone looked at, so the next account starts from its own.
    func reset() { paths = Self.saved() }

    /// Nil when we haven't looked yet. Empty when there isn't one.
    func known(_ title: TitleRoute) -> String? { paths[key(title)] }

    func path(for title: TitleRoute) async -> String? {
        if let path = known(title) { return path.isEmpty ? nil : path }
        let found: String?
        do {
            switch title {
            case .show(let id): found = try await TMDBService.tvDetail(id: id).backdrop_path
            case .film(let id): found = try await TMDBService.movieDetail(id: id).backdrop_path
            }
        } catch { return nil }
        paths[key(title)] = found ?? ""
        ResponseCache.store(paths, key: Self.cacheKey)
        return found
    }

    private func key(_ title: TitleRoute) -> String {
        switch title {
        case .show(let id): "tv-\(id)"
        case .film(let id): "movie-\(id)"
        }
    }
}

/// A title's wide picture, or its poster until (or unless) there is one.
struct TitleArtImage: View {
    let title: TitleRoute
    let name: String
    let posterPath: String?
    var size = "w780"

    @State private var path: String?

    init(title: TitleRoute, name: String, posterPath: String?, size: String = "w780") {
        self.title = title
        self.name = name
        self.posterPath = posterPath
        self.size = size
        _path = State(initialValue: TitleArt.shared.known(title))
    }

    var body: some View {
        CachedAsyncImage(
            url: path.map { $0.isEmpty ? nil : $0 } != nil ? AppConfig.backdropURL(path: path, size: size) : AppConfig.posterURL(path: posterPath),
            title: name
        )
        .task(id: title) {
            path = TitleArt.shared.known(title)
            if path == nil { path = await TitleArt.shared.path(for: title) }
        }
    }
}
