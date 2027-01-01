import Testing
@testable import IsoraWatch_Watch_App

@MainActor
struct CrownJumpTests {
    @Test func aTurnCanBeTakenBackToWhereItStarted() {
        #expect(CrownJump(from: 600, to: 1200)?.origin == 600)
        #expect(CrownJump(from: 600, to: 585)?.origin == 600)
    }

    @Test func aSmallMoveLeavesNothingToUndo() {
        #expect(CrownJump(from: 600, to: 605) == nil)
    }

    @Test func severalTurnsInARowGoBackToTheFirstPlace() {
        let first = CrownJump(from: 600, to: 1200)
        let second = CrownJump(from: 1203, to: 1500, after: first)
        #expect(second?.origin == 600)
        // Another turn is another minute to take it back.
        #expect(second != first)
        #expect(CrownJump(from: 1500, to: 602, after: second) == nil)
    }
}
