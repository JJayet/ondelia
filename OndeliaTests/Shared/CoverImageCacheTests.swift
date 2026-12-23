import Foundation
import LibraryModels
import Testing
import UIKit
@testable import Isora

@MainActor
struct CoverImageCacheTests {
    private func jpeg(side: CGFloat) -> Data? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        }.jpegData(compressionQuality: 0.8)
    }

    @Test("A size between two tiers takes the larger; one past the last takes the last")
    func tiers() {
        #expect(CoverImageCache.tier(for: 60) == 128)
        #expect(CoverImageCache.tier(for: 128) == 128)
        #expect(CoverImageCache.tier(for: 129) == 256)
        #expect(CoverImageCache.tier(for: 3000) == 1024)
    }

    @Test("A cover is decoded at the size asked for, and a replaced one is decoded again")
    func loads() async throws {
        let book = AudiobookModel(title: "Dune", author: "Frank Herbert", coverImageData: jpeg(side: 1000))
        let image = try #require(await CoverImageCache.load(for: book, tier: 256))
        #expect(max(image.size.width, image.size.height) == 256)
        #expect(CoverImageCache.cached(book.id, tier: 128) === image)
        #expect(CoverImageCache.cached(book.id, tier: 512) == nil)

        CoverImageCache.invalidate(book)
        #expect(CoverImageCache.cached(book.id, tier: 128) == nil)
    }

    @Test("An audiobook without a cover loads none")
    func noCover() async {
        #expect(await CoverImageCache.load(for: AudiobookModel(title: "Emma", author: nil), tier: 256) == nil)
    }
}
