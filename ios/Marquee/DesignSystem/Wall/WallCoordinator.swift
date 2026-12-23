import SwiftUI
import UIKit

/// Runs the wall: pinching, landing, reordering and pictures.
@MainActor
final class WallCoordinator: NSObject {
    let host = UIHostingController(rootView: AnyView(EmptyView()))
    var theme = MarqueeTheme.day
    var calm = false
    var onOpen: (WallItem, UIView) -> Void = { _, _ in }
    var menu: (WallItem) -> UIMenu? = { _ in nil }
    var onZoom: (WallZoom) -> Void = { _ in }
    var refresh: (@MainActor () async -> Void)? {
        didSet {
            guard (refresh == nil) != (wall.refreshControl == nil) else { return }
            wall.refreshControl = refresh == nil ? nil : UIRefreshControl(frame: .zero, primaryAction: UIAction { [weak self] action in
                Task {
                    await self?.refresh?()
                    (action.sender as? UIRefreshControl)?.endRefreshing()
                }
            })
        }
    }

    private let layout = WallLayout()
    private var wall: WallCollectionView!
    private var items: [WallItem] = []
    private var list: AnyHashable?
    private var zoom = WallZoom.three
    private var width: CGFloat = 0
    private var shownTheme: MarqueeTheme?

    // A pinch or the spring after it.
    private var pinchStart: CGFloat = 0
    private var hold = Hold()
    private var link: CADisplayLink?
    private var spring: LandingSpring?

    private struct Hold {
        /// How far down the held tile, 0 to 1, and where that is on screen.
        var part: CGFloat = 0.5
        var screenY: CGFloat = 0
    }

    private var scale: CGFloat { max(wall.traitCollection.displayScale, 1) }
    private var moving: Bool { link != nil || (wall.pinch?.state == .changed) }

    func makeWall() -> WallCollectionView {
        let wall = WallCollectionView(frame: .zero, collectionViewLayout: layout)
        self.wall = wall
        wall.backgroundColor = .clear
        wall.alwaysBounceVertical = true
        wall.register(WallTile.self, forCellWithReuseIdentifier: WallTile.reuseID)
        wall.dataSource = self
        wall.delegate = self
        wall.prefetchDataSource = self
        wall.accessibilityIdentifier = "wall"
        host.view.backgroundColor = .clear
        host.sizingOptions = .intrinsicContentSize
        host.safeAreaRegions = []
        wall.addSubview(host.view)
        wall.onLayout = { [weak self] in self?.fit() }
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        wall.addGestureRecognizer(pinch)
        wall.pinch = pinch
        return wall
    }

    // MARK: - Content

    func show(_ new: [WallItem], list newList: AnyHashable, zoom newZoom: WallZoom) {
        let first = list == nil
        let switched = list != newList
        list = newList
        if first {
            zoom = newZoom
            layout.position = Double(newZoom.step)
        }
        if shownTheme?.ground != theme.ground {
            shownTheme = theme
            if !first { wall.reloadData() }
        }
        if new != items { replace(with: new, toTop: switched, animated: !first && wall.window != nil) }
        if newZoom != zoom, !moving { go(to: newZoom) }
        wall.setNeedsLayout()
    }

    private func fit() {
        let margin = PosterWall<EmptyView>.margin
        let newWidth = wall.bounds.width - margin * 2
        let headerHeight = host.sizeThatFits(in: CGSize(width: wall.bounds.width, height: .greatestFiniteMagnitude)).height
        host.view.frame = CGRect(x: -margin, y: -headerHeight, width: wall.bounds.width, height: headerHeight)
        if abs(wall.contentInset.top - headerHeight) > 0.5 {
            let atTop = wall.contentOffset.y <= -wall.adjustedContentInset.top + 1
            wall.contentInset = UIEdgeInsets(top: headerHeight, left: margin, bottom: 24, right: margin)
            if atTop { wall.contentOffset = CGPoint(x: -margin, y: -wall.adjustedContentInset.top) }
        }
        guard newWidth > 0, abs(newWidth - width) > 0.5 else { return }
        width = newWidth
        layout.configure(count: items.count, width: width)
        layout.invalidateLayout()
        refreshPictures()
    }

    /// Sorting glides tiles from where they were. Only tiles that end up on screen move.
    private func replace(with new: [WallItem], toTop: Bool, animated: Bool) {
        stopSpring()
        let before = animated ? Dictionary(items.enumerated().map { ($1.id, layout.frame(at: $0)) }, uniquingKeysWith: { a, _ in a }) : [:]
        let oldOffset = wall.contentOffset.y
        let snapshot = calm && animated ? wall.snapshotView(afterScreenUpdates: false) : nil
        items = new
        layout.anchor = min(layout.anchor, max(new.count - 1, 0))
        layout.configure(count: new.count, width: width)
        wall.reloadData()
        layout.invalidateLayout()
        wall.contentOffset.y = clamped(toTop ? -.greatestFiniteMagnitude : oldOffset)
        wall.layoutIfNeeded()
        guard animated else { return }
        if let snapshot, let parent = wall.superview {
            snapshot.frame = wall.frame
            parent.insertSubview(snapshot, aboveSubview: wall)
            UIView.animate(withDuration: 0.15, animations: { snapshot.alpha = 0 }, completion: { _ in snapshot.removeFromSuperview() })
            return
        }
        let screen = wall.bounds.height
        let shift = wall.contentOffset.y - oldOffset
        for case let tile as WallTile in wall.visibleCells {
            guard let path = wall.indexPath(for: tile) else { continue }
            let item = items[path.item]
            let delay = Double(item.id.utf8.reduce(UInt32(7)) { $0 &* 31 &+ UInt32($1) } % 120) / 1000
            if let old = before[item.id] {
                let now = tile.center
                // From just off screen at the furthest, so far-away tiles don't streak past.
                let dy = min(max(old.midY + shift - now.y, -screen), screen)
                guard abs(dy) > 0.5 || abs(old.midX - now.x) > 0.5 else { continue }
                tile.transform = CGAffineTransform(translationX: old.midX - now.x, y: dy)
            } else {
                tile.alpha = 0
            }
            UIView.animate(springDuration: 0.42, bounce: 0, delay: delay, options: [.allowUserInteraction]) {
                tile.transform = .identity
                tile.alpha = 1
            }
        }
    }

    private func clamped(_ y: CGFloat) -> CGFloat {
        let top = -wall.adjustedContentInset.top
        let bottom = layout.collectionViewContentSize.height + wall.adjustedContentInset.bottom - wall.bounds.height
        return min(max(y, top), max(top, bottom))
    }

    // MARK: - Zoom

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        let point = pinch.location(in: wall)
        switch pinch.state {
        case .began:
            guard !items.isEmpty, width > 0 else { return }
            stopSpring()
            pinchStart = WallMath.tileWidth(position: layout.position, width: width)
            grab(at: point)
            wall.isScrollEnabled = false
        case .changed:
            guard pinchStart > 0, !calm else { return }
            if pinch.numberOfTouches > 1 { hold.screenY = point.y - wall.contentOffset.y }
            let wanted = pinchStart * pinch.scale
            stretch(wanted)
            move(to: WallMath.position(tileWidth: wanted, width: width))
        case .ended, .cancelled, .failed:
            wall.isScrollEnabled = true
            guard pinchStart > 0 else { return }
            let start = WallZoom.at(step: Int(layout.position.rounded()))
            let reached = calm ? pinchStart * pinch.scale : WallMath.tileWidth(position: layout.position, width: width)
            let from = calm ? zoom : start
            let landing = WallMath.landing(
                from: from,
                scale: reached / WallMath.tileWidth(from, width: width),
                velocity: pinch.state == .ended ? pinch.velocity * pinchStart / reached : 0
            )
            let ahead = WallMath.position(tileWidth: reached + pinchStart * pinch.velocity * 0.016, width: width)
            let speed = pinch.state == .ended ? (ahead - layout.position) / 0.016 : 0
            pinchStart = 0
            relax()
            land(on: landing, speed: speed)
        default:
            break
        }
    }

    /// Hold the tile under the fingers. Part way through a move the held tile stays, so nothing jumps.
    private func grab(at point: CGPoint) {
        if layout.position == layout.position.rounded() {
            let near = CGRect(x: 0, y: point.y - 1, width: width, height: 2)
            let rowGap = layout.indexes(in: near.insetBy(dx: 0, dy: -20))
            layout.anchor = rowGap.min { distance($0, point) < distance($1, point) } ?? (point.y < 0 ? 0 : items.count - 1)
        }
        let frame = layout.frame(at: layout.anchor)
        hold.screenY = point.y - wall.contentOffset.y
        hold.part = (point.y - frame.minY) / max(frame.height, 1)
    }

    private func distance(_ index: Int, _ point: CGPoint) -> CGFloat {
        let frame = layout.frame(at: index)
        return hypot(frame.midX - point.x, frame.midY - point.y)
    }

    private func move(to position: Double) {
        layout.position = position
        let frame = layout.frame(at: layout.anchor)
        wall.contentOffset.y = clamped(frame.minY + frame.height * hold.part - hold.screenY)
        layout.invalidateLayout()
    }

    /// Past the smallest and largest sizes the whole wall gives a little, then springs back.
    private func stretch(_ wanted: CGFloat) {
        let low = WallMath.tileWidth(.twelve, width: width), high = WallMath.tileWidth(.two, width: width)
        let over = wanted > high ? wanted / high - 1 : wanted < low ? wanted / low - 1 : 0
        let give = 1 + over * 0.12 / (0.12 + abs(over))
        wall.transform = CGAffineTransform(scaleX: give, y: give)
    }

    private func relax() {
        guard wall.transform != .identity else { return }
        UIView.animate(springDuration: 0.36, bounce: 0, options: [.allowUserInteraction]) { self.wall.transform = .identity }
    }

    private func go(to new: WallZoom) {
        guard width > 0, !items.isEmpty else {
            zoom = new
            layout.position = Double(new.step)
            layout.invalidateLayout()
            return
        }
        stopSpring()
        let middle = CGPoint(x: width / 2, y: wall.contentOffset.y + max(wall.adjustedContentInset.top, wall.bounds.height * 0.4))
        grab(at: middle)
        land(on: new, speed: 0)
    }

    private func land(on new: WallZoom, speed: Double) {
        if new != zoom { Haptics.tick() }
        zoom = new
        onZoom(new)
        let target = Double(new.step)
        if calm {
            UIView.transition(with: wall, duration: 0.15, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                self.move(to: target)
                self.wall.layoutIfNeeded()
            }
            refreshPictures()
            return
        }
        guard layout.position != target else {
            refreshPictures()
            return
        }
        spring = LandingSpring(start: layout.position, target: target, speed: speed, began: CACurrentMediaTime())
        let link = CADisplayLink(target: WeakLink { [weak self] in self?.tick() }, selector: #selector(WeakLink.fire))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func tick() {
        guard let spring, let link else { return }
        let time = link.targetTimestamp - spring.began
        if spring.finished(at: time) {
            stopSpring()
            move(to: spring.target)
            refreshPictures()
        } else {
            let last = Double(WallZoom.allCases.count - 1)
            move(to: min(max(spring.value(at: time), 0), last))
        }
    }

    private func stopSpring() {
        link?.invalidate()
        link = nil
        spring = nil
    }

    // MARK: - Pictures

    private func refreshPictures() {
        guard width > 0 else { return }
        let tile = WallMath.tileWidth(zoom, width: width)
        for case let cell as WallTile in wall.visibleCells {
            guard let path = wall.indexPath(for: cell), path.item < items.count else { continue }
            cell.settle(items[path.item], zoom: zoom, tileWidth: tile, scale: scale)
        }
    }
}

/// Finishes a pinch with `glide`'s values, starting from its place and speed.
private struct LandingSpring {
    let start: Double, target: Double, speed: Double, began: CFTimeInterval
    private static let omega = 2 * Double.pi / 0.42

    func value(at time: Double) -> Double {
        let distance = start - target
        return target + (distance + (speed + Self.omega * distance) * time) * exp(-Self.omega * time)
    }

    func finished(at time: Double) -> Bool {
        time > 0.1 && abs(value(at: time) - target) < 0.0015
    }
}

/// CADisplayLink keeps its target alive; this one lets go.
private final class WeakLink {
    private let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func fire() { action() }
}

extension WallCoordinator: UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: WallTile.reuseID, for: indexPath) as! WallTile
        let tile = WallMath.tileWidth(zoom, width: max(width, 1))
        cell.show(items[indexPath.item], theme: theme, zoom: zoom, tileWidth: tile, scale: scale)
        cell.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Larger posters") { [weak self] _ in self?.nudge(1) ?? false },
            UIAccessibilityCustomAction(name: "Smaller posters") { [weak self] _ in self?.nudge(-1) ?? false },
        ]
        return cell
    }

    private func nudge(_ by: Int) -> Bool {
        let next = WallZoom.at(step: zoom.step + by)
        guard next != zoom else { return false }
        go(to: next)
        return true
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let cell = collectionView.cellForItem(at: indexPath) else { return }
        onOpen(items[indexPath.item], cell)
    }

    func collectionView(
        _ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let path = indexPaths.first, let menu = menu(items[path.item]) else { return nil }
        return UIContextMenuConfiguration(identifier: path as NSIndexPath, previewProvider: nil) { _ in menu }
    }

    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        guard !moving else { return }
        ImageCache.shared.prefetch(urls(indexPaths), maxPixel: pixels)
    }

    func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        ImageCache.shared.cancelPrefetch(urls(indexPaths), maxPixel: pixels)
    }

    private var pixels: CGFloat { WallTile.pixels(WallMath.tileWidth(zoom, width: max(width, 1)), scale) }

    private func urls(_ paths: [IndexPath]) -> [URL] {
        let size = PosterSize.path(forWidth: WallMath.tileWidth(zoom, width: max(width, 1)), scale: scale)
        return paths.compactMap { $0.item < items.count ? AppConfig.posterURL(path: items[$0.item].posterPath, size: size) : nil }
    }
}
