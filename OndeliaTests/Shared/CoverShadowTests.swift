import SwiftUI
import Testing
@testable import Isora

@MainActor
struct CoverShadowTests {
    private let side: CGFloat = 112

    @Test("The shadow drawn once looks like SwiftUI's own")
    func looksTheSame() throws {
        let cover = RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.black).frame(width: side, height: side)
        let image = try #require(RenderedPixels(
            cover.background { CoverShadow(side: side, cornerRadius: 16, radius: 13.4, y: 6.7) }
                .environment(\.colorScheme, .dark),
            width: 220, height: 220
        ))
        let reference = try #require(RenderedPixels(
            cover.shadow(color: .black.opacity(0.5), radius: 13.4, y: 6.7), width: 220, height: 220
        ))
        #expect(image[0, 0] == 255 && reference[0, 0] == 255)
        // It is there at all, and falls downwards.
        #expect(reference[110, 170] < 200)
        #expect(image[110, 170] < image[110, 49])

        let difference = image.largestDifference(from: reference)
        #expect(difference.shades <= 10, "\(difference)")
    }

    @Test("Nothing is drawn where the cover goes, so one still being decoded is not darkened")
    func hollow() throws {
        let shadow = try #require(RenderedPixels(
            CoverShadow(side: side, cornerRadius: 16, radius: 13.4, y: 6.7), width: 220, height: 220
        ))
        #expect(shadow[110, 110] == 255)
        #expect(shadow[110, 160] == 255)
    }

    @Test("A light screen gets a fainter shadow than a dark one")
    func lightMode() {
        #expect(CoverShadow.strength(0.5, in: .dark) == 0.5)
        #expect(CoverShadow.strength(0.5, in: .light) == 0.2)
    }

    @Test("Covers of nearly the same size share one image")
    func shared() {
        let first = CoverShadowCache.image(side: 112, cornerRadius: 16, radius: 13.44, y: 6.72)
        #expect(CoverShadowCache.image(side: 112.33, cornerRadius: 16, radius: 13.48, y: 6.74) === first)
        #expect(CoverShadowCache.image(side: 56, cornerRadius: 13, radius: 6.72, y: 3.36) !== first)
    }
}
