import Foundation
import Testing
@testable import Isora

@Suite("Shake detection")
struct ShakeDetectorTests {
    /// Feeds readings of one strength per 0.02 s, as the phone does, and says whether any completed a shake.
    private func shakes(_ strengths: [Double]) -> Bool {
        var detector = ShakeDetector()
        var found = false
        for (index, strength) in strengths.enumerated() where detector.add(x: strength, y: 0, z: 0, at: Double(index) * 0.02) {
            found = true
        }
        return found
    }

    private let rest = [Double](repeating: 1, count: 5)
    private let jolt = [Double](repeating: 2.6, count: 4)

    @Test("Three hard jolts in a row are a shake")
    func shake() {
        #expect(shakes(jolt + rest + jolt + rest + jolt))
    }

    @Test("Lying still, one bump and one long push are not")
    func others() {
        #expect(!shakes([Double](repeating: 1, count: 200)))
        #expect(!shakes(rest + jolt + rest))
        #expect(!shakes([Double](repeating: 2.6, count: 200)))
    }

    @Test("Jolts seconds apart, as in a pocket, are not")
    func apart() {
        let pause = [Double](repeating: 1, count: 50)
        #expect(!shakes(jolt + pause + jolt + pause + jolt + pause + jolt))
    }
}
