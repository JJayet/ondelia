import SwiftUI
import Testing
@testable import Isora

@MainActor
struct BlurredDiscTests {
    @Test("The strength at the centre is what the formula for a blurred disc gives", arguments: [
        (221.0, 90.0), (176.0, 96.0), (605.0, 90.0)
    ])
    func centre(radius: Double, blur: Double) {
        let expected = 1 - exp(-radius * radius / (2 * blur * blur))
        let strength = BlurredDisc.strength(at: 0, radius: radius, blur: blur)
        #expect(abs(strength - expected) < 0.005)
    }

    @Test("It fades outwards, to nothing three blurs past the edge")
    func fades() {
        let strengths = stride(from: 0.0, through: 491, by: 20).map {
            BlurredDisc.strength(at: $0, radius: 221, blur: 90)
        }
        #expect(zip(strengths, strengths.dropFirst()).allSatisfy { $0 > $1 })
        #expect(BlurredDisc.strength(at: 491, radius: 221, blur: 90) < 0.005)
        #expect(BlurredDisc.strength(at: 10, radius: 0, blur: 90) == 0)
    }

    @Test("It looks like SwiftUI's own blur")
    func looksTheSame() throws {
        let disc = BlurredDisc(color: .black, diameter: 160, blur: 32).opacity(0.5)
        let blurred = Circle().fill(.black).frame(width: 160, height: 160).blur(radius: 32).opacity(0.5)
        let image = try #require(RenderedPixels(onScreen: disc, width: 370, height: 370))
        let reference = try #require(RenderedPixels(onScreen: blurred, width: 370, height: 370))
        // Both are there: white in the corner, half black in the middle.
        for drawing in [image, reference] {
            try #require(drawing[0, 0] > 250 && (110...160).contains(drawing[185, 185]), "\(drawing[0, 0]) \(drawing[185, 185])")
        }

        let difference = image.largestDifference(from: reference)
        #expect(difference.shades <= 6, "\(difference)")
    }
}
