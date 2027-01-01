import Testing
@testable import Isora

@MainActor
@Suite("The player's bar")
struct ChapterScrubberTests {
    @Test("A swipe of VoiceOver moves by half a minute in a chapter, five minutes in a whole audiobook", arguments: [
        (span: 1200.0, seconds: 30.0), (span: 7200.0, seconds: 30.0), (span: 36000.0, seconds: 300.0)
    ])
    func stepInSeconds(span: Double, seconds: Double) {
        #expect(abs(ChapterScrubber.step(over: span) * span - seconds) < 0.001)
    }

    @Test("A chapter shorter than the step is one step long", arguments: [0.0, 0.5, 12.0])
    func neverPastTheEnd(span: Double) {
        let step = ChapterScrubber.step(over: span)
        #expect(step > 0 && step <= 1)
    }
}
