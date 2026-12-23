import SwiftUI

/// A poster or still. Already in memory: there at once. Downloaded: fades in.
/// With no picture, `title` stands in for it.
struct CachedAsyncImage: View {
    @Environment(\.marqueeTheme) private var theme
    let url: URL?
    let contentMode: ContentMode
    let title: String?

    @State private var image: UIImage?
    @State private var shownURL: URL?
    @State private var failed = false

    init(url: URL?, contentMode: ContentMode = .fill, title: String? = nil) {
        self.url = url
        self.contentMode = contentMode
        self.title = title
        let ready = url.flatMap { ImageCache.shared.cached($0) }
        _image = State(initialValue: ready)
        _shownURL = State(initialValue: ready == nil ? nil : url)
    }

    var body: some View {
        ZStack {
            Rectangle().fill(theme.soft)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if let title, failed || url == nil {
                Text(title)
                    .houseText(.caption)
                    .foregroundStyle(theme.muted)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .padding(8)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipped()
        .task(id: url) { await load() }
    }

    private func load() async {
        guard url != shownURL || image == nil else { return }
        failed = false
        guard let url else {
            image = nil
            shownURL = nil
            return
        }
        if let ready = ImageCache.shared.cached(url) {
            image = ready
            shownURL = url
            return
        }
        if shownURL != nil { image = nil }
        let loaded = await ImageCache.shared.image(for: url)
        guard !Task.isCancelled else { return }
        withAnimation(MarqueeMotion.reduced) { image = loaded }
        shownURL = loaded == nil ? nil : url
        failed = loaded == nil
    }
}
