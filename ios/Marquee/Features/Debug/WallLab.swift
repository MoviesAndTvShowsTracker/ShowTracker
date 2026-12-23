#if DEBUG || PERF
import SwiftUI

/// `-startTab=wall`: 2,000 tiles to measure the poster wall with.
struct WallLab: View {
    @Environment(\.marqueeTheme) private var theme
    @State private var items: [WallItem] = []
    @State private var zoom = WallZoom.three
    @State private var shuffles = 0

    var body: some View {
        PosterWall(items: items, zoom: $zoom, list: "lab", onOpen: { _, _ in }, menu: { _ in nil }) {
            HStack {
                Text("Wall").houseText(.title)
                Spacer()
                Button("Sort") { items.shuffle() }.buttonStyle(HousePillStyle())
                Picker("Across", selection: $zoom) {
                    ForEach(WallZoom.allCases, id: \.self) { Text("\($0.rawValue)") }
                }
            }
            .padding(16)
        }
        .ignoresSafeArea()
        .background(theme.ground)
        .task { await load() }
    }

    private func load() async {
        let pages = await withTaskGroup(of: [MediaItem].self) { group in
            for page in 1...8 {
                for path in ["discover/movie", "discover/tv"] {
                    group.addTask { (try? await TMDBService.fetchPaged(path, page: page).results) ?? [] }
                }
            }
            var all: [MediaItem] = []
            for await page in group { all += page }
            return all
        }
        let posters: [String] = pages.compactMap { $0.poster_path }
        items = (0..<2000).map { tile($0, posters) }
    }

    private func tile(_ index: Int, _ posters: [String]) -> WallItem {
        let bare = posters.isEmpty || index % 97 == 5
        return WallItem(
            id: "\(index)",
            title: "Title \(index)",
            posterPath: bare ? nil : posters[index % posters.count],
            progress: index % 3 == 0 ? Double(index % 10) / 10 : nil,
            spoken: "Title \(index)"
        )
    }
}
#endif
