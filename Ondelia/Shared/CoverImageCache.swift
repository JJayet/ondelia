import LibraryModels
import UIKit

/// Decoded covers, kept between row rebuilds.
///
/// Decoding a cover takes far longer than drawing a row, and a scrolling library draws rows
/// constantly. Lists therefore ask for a cover at the size they draw it (`CoverArtView`), which is
/// decoded off the main actor and is a tenth of the memory. Only what fills the screen, and what
/// needs an image at once, takes the full one.
///
/// `totalCostLimit` caps the memory: an unbounded cache got the app killed. `NSCache` also
/// drops everything under memory pressure on its own.
@MainActor
enum CoverImageCache {
    private static let memoryLimit = 64 * 1024 * 1024

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = memoryLimit
        return cache
    }()

    private static let decoder = CoverDecoder()

    /// The sizes covers are decoded at, longest side in pixels. Few, so that a cover drawn at two
    /// nearly equal sizes is decoded once.
    nonisolated static let tiers = [128, 256, 512, Int(UIImage.coverMaxPixels)]

    /// The smallest size that fills `pixels`.
    nonisolated static func tier(for pixels: CGFloat) -> Int {
        tiers.first { CGFloat($0) >= pixels } ?? tiers[tiers.count - 1]
    }

    /// The full cover, decoded here and now if it is not in memory.
    static func image(for audiobook: AudiobookModel?) -> UIImage? {
        guard let audiobook else { return nil }
        let full = tiers[tiers.count - 1]
        if let cached = cached(audiobook.id, tier: full) { return cached }
        guard let data = audiobook.coverImageData, let image = UIImage(data: data) else { return nil }
        store(image, for: audiobook.id, tier: full)
        return image
    }

    /// A cover already in memory that is at least `tier` large.
    static func cached(_ bookID: UUID, tier: Int) -> UIImage? {
        for candidate in tiers where candidate >= tier {
            if let image = cache.object(forKey: key(bookID, candidate)) { return image }
        }
        return nil
    }

    /// A cover already in memory at `tier`, or else the largest there is.
    static func nearest(_ bookID: UUID, tier: Int) -> UIImage? {
        cached(bookID, tier: tier) ?? tiers.reversed().lazy.compactMap { cache.object(forKey: key(bookID, $0)) }.first
    }

    /// The cover at `tier`, decoded off the main actor. Nil for an audiobook without one, and when
    /// the row that asked has scrolled away meanwhile.
    static func load(for audiobook: AudiobookModel, tier: Int) async -> UIImage? {
        let bookID = audiobook.id
        if let cached = cached(bookID, tier: tier) { return cached }
        guard let data = audiobook.coverImageData else { return nil }
        let asked = CoverRevision.shared.value
        guard let image = await decoder.decode(data, maxPixels: tier) else { return nil }
        // Replaced while it was being decoded: this is the old one.
        guard asked == CoverRevision.shared.value else { return nil }
        store(image, for: bookID, tier: tier)
        return image
    }

    /// Call after writing `coverImageData`, or the old cover keeps being drawn — and, with it,
    /// the tint every screen the book appears on is painted with.
    static func invalidate(_ audiobook: AudiobookModel) {
        for tier in tiers { cache.removeObject(forKey: key(audiobook.id, tier)) }
        CoverTintCache.invalidate(audiobook)
        CoverRevision.shared.value += 1
    }

    private static func store(_ image: UIImage, for bookID: UUID, tier: Int) {
        cache.setObject(image, forKey: key(bookID, tier), cost: image.decodedByteCount)
    }

    private static func key(_ bookID: UUID, _ tier: Int) -> NSString {
        "\(bookID.uuidString)-\(tier)" as NSString
    }
}

/// Changes when any cover was replaced: views that hold a decoded cover ask for it again.
@MainActor
@Observable
final class CoverRevision {
    static let shared = CoverRevision()
    fileprivate(set) var value = 0
}

/// One cover at a time, and none for a row that is gone: a fast scroll asks for hundreds.
private actor CoverDecoder {
    func decode(_ data: Data, maxPixels: Int) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return UIImage.coverThumbnail(from: data, maxPixels: maxPixels)
    }
}

private extension UIImage {
    /// What the decoded bitmap costs, for `NSCache` accounting. Falls back to the pixel count at
    /// 4 bytes per pixel when there is no `CGImage` to measure.
    var decodedByteCount: Int {
        guard let cgImage else {
            return Int(size.width * scale) * Int(size.height * scale) * 4
        }
        return cgImage.bytesPerRow * cgImage.height
    }
}
