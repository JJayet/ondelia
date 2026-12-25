import Foundation
import Testing
@testable import Isora

struct SwipeDownGestureTests {
    private func verdict(_ width: CGFloat, _ height: CGFloat, after elapsed: TimeInterval = 0.2) -> SwipeDownRecognizer.Verdict {
        SwipeDownRecognizer.verdict(travel: CGSize(width: width, height: height), elapsed: elapsed)
    }

    @Test("Down far enough closes the player, straight or slanted")
    func closes() {
        #expect(verdict(0, 40) == .succeeds)
        #expect(verdict(-30, 45) == .succeeds)
        #expect(verdict(5, 300, after: 0.05) == .succeeds)
    }

    @Test("A tap that slips, or a swipe still on its way, waits")
    func waits() {
        #expect(verdict(0, 0) == .waits)
        #expect(verdict(6, -5) == .waits)
        #expect(verdict(4, 30) == .waits)
    }

    @Test("Sideways is the scrubber's, and up is nobody's")
    func otherDirections() {
        #expect(verdict(50, 20) == .fails)
        #expect(verdict(-50, 50) == .fails)
        #expect(verdict(0, -40) == .fails)
    }

    @Test("A finger that rests first is holding a button or a menu")
    func holds() {
        #expect(verdict(0, 60, after: 0.7) == .fails)
    }
}
