import UIKit
import XCTest
@testable import Marquee

final class ImageCacheTests: XCTestCase {
    private let url = URL(string: "https://image.test/w342/poster.jpg")!

    override func setUp() {
        StubURLProtocol.reset()
        StubURLProtocol.handler = nil
    }

    private func cache() -> ImageCache {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return ImageCache(session: URLSession(configuration: config))
    }

    private func fixture(width: Int, height: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
            .jpegData(withCompressionQuality: 0.5) { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: width, height: height)) }
    }

    func testSmallestSizeWithinTenPercent() {
        XCTAssertEqual(PosterSize.path(forWidth: 31, scale: 3), "w92")   // 93 px
        XCTAssertEqual(PosterSize.path(forWidth: 46, scale: 3), "w154")  // 138 px
        XCTAssertEqual(PosterSize.path(forWidth: 72, scale: 3), "w342")  // 216 px, w185 is too small
        XCTAssertEqual(PosterSize.path(forWidth: 121, scale: 3), "w342") // 363 px, within 10%
        XCTAssertEqual(PosterSize.path(forWidth: 181, scale: 3), "w500") // 543 px, within 10%
        XCTAssertEqual(PosterSize.path(forWidth: 900, scale: 3), "w780")
    }

    func testDecodesToRequestedSize() async throws {
        let data = fixture(width: 1000, height: 1500)
        StubURLProtocol.handler = { _ in (200, data, 0) }
        let loaded = await cache().image(for: url, maxPixel: 300)
        let image = try XCTUnwrap(loaded)
        XCTAssertEqual(image.size.width * image.scale, 200, accuracy: 1)
        XCTAssertEqual(image.size.height * image.scale, 300, accuracy: 1)
    }

    func testSameURLTwiceDownloadsOnce() async {
        let data = fixture(width: 20, height: 30)
        StubURLProtocol.handler = { _ in (200, data, 0.1) }
        let (cache, url) = (cache(), url)
        async let a = cache.image(for: url)
        async let b = cache.image(for: url)
        let both = await (a, b)
        XCTAssertNotNil(both.0)
        XCTAssertNotNil(both.1)
        XCTAssertEqual(StubURLProtocol.count, 1)
        XCTAssertNotNil(cache.cached(url))
    }

    func testFailureIsNotCached() async {
        let data = fixture(width: 20, height: 30)
        StubURLProtocol.handler = { _ in (500, data, 0) }
        let cache = cache()
        let first = await cache.image(for: url)
        XCTAssertNil(first)
        StubURLProtocol.handler = { _ in (200, data, 0) }
        let second = await cache.image(for: url)
        XCTAssertNotNil(second)
    }

    func testOneCallerLeavingDoesNotSpoilItForAnother() async {
        let data = fixture(width: 20, height: 30)
        StubURLProtocol.handler = { _ in (200, data, 0.2) }
        let cache = cache()
        let url = url
        let leaving = Task { await cache.image(for: url) }
        let staying = Task { await cache.image(for: url) }
        try? await Task.sleep(for: .milliseconds(50))
        leaving.cancel()
        let image = await staying.value
        XCTAssertNotNil(image)
    }
}
