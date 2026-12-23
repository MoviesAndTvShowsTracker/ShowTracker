import PhotosUI
import SwiftUI

/// See it first, choose how it looks, then send it.
struct ShareSheet: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let picture: SharePicture

    @State private var look = ShareLook.night
    @State private var together: Bool
    @State private var images: [UIImage] = []
    @State private var ready = false
    @State private var lit = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var photoFailed = false
    @State private var copied = false

    init(picture: SharePicture) {
        self.picture = picture
        _together = State(initialValue: picture.sawItTogether)
    }

    private var view: SharePictureView { SharePictureView(picture: picture, look: look, images: images, photo: look == .photo ? photo : nil, together: together) }

    var body: some View {
        VStack(spacing: 12) {
            preview
            if let partner = picture.partner {
                Toggle(isOn: $together.animation(MarqueeMotion.reduced)) { Text("Show \(partner)").houseText(.row).foregroundStyle(theme.ink) }
                    .tint(theme.seat)
                    .padding(.horizontal, 4)
            }
            HouseSegments(selection: $look, options: ShareLook.allCases.map { ($0, $0.title) })
            main
            second
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 4)
        .background(theme.ground)
        .presentationDragIndicator(.visible)
        .presentationBackground(theme.ground)
        .task { await load() }
        .task(id: picked) { await usePicked() }
        .onChange(of: look) { copied = false }
        .onChange(of: together) { copied = false }
    }

    private var preview: some View {
        GeometryReader { space in
            let scale = max(0.1, min(space.size.width / SharePictureView.size.width, space.size.height / SharePictureView.size.height))
            var shown = view
            let _ = shown.lit = lit
            shown
                .background { if look == .photo, photo == nil { Color(hex: 0x4A3A3F) } }
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(theme.ink.opacity(0.14), lineWidth: 1) }
                .scaleEffect(scale)
                .frame(width: space.size.width, height: space.size.height)
        }
        .frame(minHeight: 200)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("share-preview")
        .accessibilityLabel("Preview. \([picture.title, picture.big, picture.words(together: together)].compactMap { $0 }.joined(separator: ". ")).")
    }

    @ViewBuilder
    private var main: some View {
        if look == .photo, photo == nil {
            PhotosPicker(selection: $picked, matching: .images) { Text("Choose a photo") }.buttonStyle(HousePillStyle(wide: true))
        } else {
            let view = view
            ShareLink(item: SharedImage(name: picture.title) { view.png() }, preview: SharePreview(picture.title, image: Image(uiImage: images.first ?? UIImage()))) { Text("Share") }
                .buttonStyle(HousePillStyle(wide: true))
                .disabled(!ready)
        }
    }

    private var hasSecond: Bool { look == .photo || picture.link != nil }

    @ViewBuilder
    private var second: some View {
        Group {
            if look == .photo {
                if photo == nil {
                    Button(photoFailed ? "That photo wouldn't open. Try another." : copied ? "Copied. Paste it on your story." : "Copy as a sticker") { copy() }
                        .disabled(!ready || photoFailed)
                } else {
                    PhotosPicker(selection: $picked, matching: .images) { Text("Choose another photo") }
                }
            } else if let link = picture.link {
                ShareLink(item: link, message: Text(picture.title)) { Text("Send a link instead") }
            } else {
                Color.clear.frame(height: 20)
            }
        }
        .buttonStyle(.plain)
        .houseText(.row)
        .multilineTextAlignment(.center)
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity, minHeight: hasSecond ? 44 : 0)
        .contentShape(Rectangle())
    }

    private func copy() {
        guard let png = view.sticker()?.pngData() else { return }
        UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
        Haptics.seat()
        copied = true
        AccessibilityNotification.Announcement("Copied").post()
    }

    // MARK: - Pictures

    private func load() async {
        guard !ready else { return }
        switch picture.scene {
        case .rating, .episodes:
            var path: String?
            if let art = picture.art { path = await TitleArt.shared.path(for: art) }
            // The page already has this one, so there's something to see at once.
            let quick = path.flatMap { AppConfig.backdropURL(path: $0, size: "w1280") } ?? AppConfig.posterURL(path: picture.posterPath, size: "w780")
            if let quick, let still = await ImageCache.shared.image(for: quick) { images = [still] }
            light()
            // Sharp enough to fill a story from edge to edge.
            if let path, let url = AppConfig.backdropURL(path: path, size: "original"), let still = await ImageCache.shared.image(for: url, maxPixel: 2200) { images = [still] }
        case .posters(let paths):
            let urls = paths.compactMap { AppConfig.posterURL(path: $0, size: "w500") }
            // Starts them together; the loop below keeps their order.
            ImageCache.shared.prefetch(urls, maxPixel: 750)
            for url in urls { if let poster = await ImageCache.shared.image(for: url, maxPixel: 750) { images.append(poster) } }
            light()
        case .nights:
            light()
        }
    }

    private func light() {
        guard !Task.isCancelled else { return }
        ready = true
        if reduceMotion { withAnimation(nil) { lit = true } } else { lit = true }
    }

    private func usePicked() async {
        guard let picked else { return }
        photoFailed = false
        let data = try? await picked.loadTransferable(type: Data.self)
        let image = await Task.detached { data.flatMap { ImageCache.decode($0, maxPixel: 3000) } }.value
        guard !Task.isCancelled else { return }
        photoFailed = image == nil
        if let image { photo = image }
        self.picked = nil
    }
}
