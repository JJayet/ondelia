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
        let disc = BlurredDisc(color: .black, diameter: 200, blur: 40).opacity(0.5)
        let blurred = Circle().fill(.black).frame(width: 200, height: 200).blur(radius: 40).opacity(0.5)
        let image = try #require(RenderedPixels(disc, width: 460, height: 460))
        let reference = try #require(RenderedPixels(blurred, width: 460, height: 460))
        #expect(reference[230, 230] < 160)

        let difference = image.largestDifference(from: reference)
        #expect(difference.shades <= 6, "\(difference)")
    }
}
