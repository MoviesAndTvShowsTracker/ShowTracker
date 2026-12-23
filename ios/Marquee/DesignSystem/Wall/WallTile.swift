import UIKit

/// One poster on the wall. Plain UIKit, because hundreds can be on screen at once.
final class WallTile: UICollectionViewCell {
    static let reuseID = "WallTile"

    private let picture = UIImageView()
    private let name = UILabel()
    private let track = UIView()
    private let bar = UIView()
    private var progress: Double?
    private var url: URL?
    private var loading: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerCurve = .continuous
        name.numberOfLines = 0
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.6
        name.font = UIFont(name: HouseText.small.fontName(bold: UIAccessibility.isBoldTextEnabled), size: 13)
        track.layer.cornerCurve = .continuous
        track.clipsToBounds = true
        track.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        contentView.addSubview(picture)
        picture.addSubview(name)
        contentView.addSubview(track)
        track.addSubview(bar)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override func prepareForReuse() {
        super.prepareForReuse()
        loading?.cancel()
        url = nil
        picture.image = nil
        transform = .identity
        alpha = 1
        layer.removeAllAnimations()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Layer frames change on every step of a pinch; never let them animate on their own.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.frame = contentView.bounds
        name.frame = picture.bounds.insetBy(dx: 5, dy: 5)
        let inset = max(6, bounds.width * 0.07)
        let height: CGFloat = 5
        track.frame = CGRect(x: inset, y: bounds.height - inset - height, width: bounds.width - inset * 2, height: height)
        track.layer.cornerRadius = height / 2
        bar.frame = CGRect(x: 0, y: 0, width: track.bounds.width * (progress ?? 0), height: height)
        if effectiveUserInterfaceLayoutDirection == .rightToLeft {
            bar.frame.origin.x = track.bounds.width - bar.frame.width
        }
        CATransaction.commit()
    }

    override var isHighlighted: Bool {
        didSet {
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            UIView.animate(springDuration: 0.18, bounce: 0.1, options: [.allowUserInteraction, .beginFromCurrentState]) {
                self.picture.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
                self.track.transform = self.picture.transform
            }
        }
    }

    func show(_ item: WallItem, theme: MarqueeTheme, zoom: WallZoom, tileWidth: CGFloat, scale: CGFloat) {
        name.text = item.title
        name.textColor = UIColor(theme.muted)
        picture.backgroundColor = UIColor(theme.soft)
        bar.backgroundColor = UIColor(theme.seat)
        progress = item.progress
        accessibilityLabel = item.spoken
        settle(item, zoom: zoom, tileWidth: tileWidth, scale: scale)
        setNeedsLayout()
    }

    /// Fetch the sharpest picture this size needs. Whatever is showing stays until it arrives.
    func settle(_ item: WallItem, zoom: WallZoom, tileWidth: CGFloat, scale: CGFloat) {
        picture.layer.cornerRadius = zoom.corner
        track.isHidden = item.progress == nil || zoom.rawValue > 3
        let size = PosterSize.path(forWidth: tileWidth, scale: scale)
        let wanted = AppConfig.posterURL(path: item.posterPath, size: size)
        let pixels = Self.pixels(tileWidth, scale)
        guard let wanted else {
            name.isHidden = false
            return
        }
        guard wanted != url else { return }
        loading?.cancel()
        url = wanted
        if let ready = ImageCache.shared.cached(wanted, maxPixel: pixels) {
            picture.image = ready
            name.isHidden = true
            return
        }
        name.isHidden = true
        let fades = picture.image == nil
        loading = Task { [weak self] in
            let image = await ImageCache.shared.image(for: wanted, maxPixel: pixels)
            guard let self, !Task.isCancelled, self.url == wanted else { return }
            guard let image else {
                self.url = nil
                self.name.isHidden = self.picture.image != nil
                return
            }
            if fades {
                UIView.transition(with: self.picture, duration: 0.15, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                    self.picture.image = image
                }
            } else {
                self.picture.image = image
            }
        }
    }

    /// Longest side in pixels. Rounded up to a whole point so every tile of one size shares a key.
    static func pixels(_ tileWidth: CGFloat, _ scale: CGFloat) -> CGFloat {
        (tileWidth * 1.5).rounded(.up) * scale
    }
}
