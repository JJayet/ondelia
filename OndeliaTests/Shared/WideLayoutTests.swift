import CoreGraphics
import Testing
@testable import Isora

@Suite("Wide layouts")
struct WideLayoutTests {
    @Test("Only iPhone Duo closed is a short screen", arguments: [
        (466, 678, true),
        (402, 874, false),
        (375, 667, false),
        (951, 669, false),
        (1210, 834, false)
    ])
    func shortScreen(width: Int, height: Int, isShort: Bool) {
        #expect(WideLayout.isShort(width: CGFloat(width), height: CGFloat(height)) == isShort)
    }

    @Test("The left column keeps its width in a large window, and a third of a smaller one")
    func leadingColumn() {
        #expect(WideLayout.leading(320, in: 1000) == 320)
        #expect(WideLayout.leading(320, in: 700) == 238)
    }
}
