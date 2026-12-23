import Foundation

enum TMDBService {
    static func fetchPaged(_ path: String, page: Int = 1) async throws -> TMDBPaged<MediaItem> {
        try await APIClient.shared.get(
            "/api/tmdb/\(path)",
            query: [URLQueryItem(name: "page", value: String(page))],
            auth: false
        )
    }

    static func movieDetail(id: Int) async throws -> MovieDetail {
        try await APIClient.shared.get(
            "/api/tmdb/movie/\(id)",
            query: [URLQueryItem(name: "append_to_response", value: "credits,similar")],
            auth: false
        )
    }

    static func tvDetail(id: Int) async throws -> TVDetail {
        try await APIClient.shared.get(
            "/api/tmdb/tv/\(id)",
            query: [URLQueryItem(name: "append_to_response", value: "credits,similar")],
            auth: false
        )
    }

    static func season(tvId: Int, season: Int) async throws -> SeasonDetail {
        try await APIClient.shared.get("/api/tmdb/tv/\(tvId)/season/\(season)", auth: false)
    }

    static func person(id: Int) async throws -> PersonDetail {
        try await APIClient.shared.get(
            "/api/tmdb/person/\(id)",
            query: [URLQueryItem(name: "append_to_response", value: "combined_credits")],
            auth: false
        )
    }

    static func titles(_ request: DiscoverRequest, page: Int = 1) async throws -> TMDBPaged<MediaItem> {
        var query = request.params.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        query.append(URLQueryItem(name: "page", value: String(page)))
        return try await APIClient.shared.get("/api/tmdb/\(request.path)", query: query, auth: false)
    }

    static func trailerURL(id: Int, kind: MediaKind) async -> URL? {
        let path = kind == .movie ? "movie" : "tv"
        guard let res: TMDBVideoList = try? await APIClient.shared.get("/api/tmdb/\(path)/\(id)/videos", auth: false) else { return nil }
        let youtube = (res.results ?? []).filter { $0.site == "YouTube" && $0.type == "Trailer" }
        guard let pick = youtube.first(where: { $0.official == true }) ?? youtube.first else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(pick.key)")
    }

    static func search(query: String, page: Int = 1) async throws -> TMDBPaged<MediaItem> {
        try await APIClient.shared.get(
            "/api/tmdb/search/multi",
            query: [URLQueryItem(name: "query", value: query), URLQueryItem(name: "page", value: String(page))],
            auth: false
        )
    }
}
