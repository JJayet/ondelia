import Foundation
import Testing
@testable import Isora

@Suite("Pauses in a narration")
struct PauseFinderTests {
    /// Runs `(level, seconds)` stretches through the finder.
    private func pauses(in stretches: [(level: Float, seconds: Double)]) -> [Range<TimeInterval>] {
        var finder = PauseFinder()
        var found: [Range<TimeInterval>] = []
        var index = 0
        for stretch in stretches {
            for _ in 0..<Int((stretch.seconds / PauseFinder.window).rounded()) {
                if let pause = finder.add(level: stretch.level, at: Double(index) * PauseFinder.window) { found.append(pause) }
                index += 1
            }
        }
        if let pause = finder.end(at: Double(index) * PauseFinder.window) { found.append(pause) }
        return found
    }

    private func isClose(_ a: Range<TimeInterval>?, _ b: Range<TimeInterval>) -> Bool {
        guard let a else { return false }
        return abs(a.lowerBound - b.lowerBound) < 0.03 && abs(a.upperBound - b.upperBound) < 0.03
    }

    @Test("A long pause is found, with room left on both sides; a breath is not one")
    func longAndShort() {
        let found = pauses(in: [(0.1, 2), (0.001, 0.4), (0.1, 2), (0.001, 2), (0.1, 1)])
        #expect(found.count == 1)
        #expect(isClose(found.first, 4.55..<6.15))
    }

    @Test("A quiet passage and a noisy recording's hiss are told apart by the voice around them")
    func relative() {
        // A whisper at a tenth of the voice is still the voice.
        #expect(pauses(in: [(0.1, 2), (0.01, 2), (0.1, 1)]).isEmpty)
        // Hiss under a quiet voice stays below it.
        #expect(pauses(in: [(0.02, 2), (0.0005, 2), (0.02, 1)]).count == 1)
        // Loud room noise is never a pause.
        #expect(pauses(in: [(0.6, 2), (0.02, 2), (0.6, 1)]).isEmpty)
    }

    @Test("Silence at the start and at the end of the file counts")
    func edges() {
        #expect(pauses(in: [(0, 2), (0.1, 1), (0, 2)]).count == 2)
        #expect(pauses(in: [(0.1, 3)]).isEmpty)
    }

    @Test("A pause plays three times faster, but never so fast that a tick looks like a seek")
    func rate() {
        #expect(PauseSkip.rate(at: 1) == 3)
        #expect(PauseSkip.rate(at: 3) == 5)
        for speed in stride(from: PlaybackSpeed.range.lowerBound, through: PlaybackSpeed.range.upperBound, by: 0.25) {
            #expect(PauseSkip.rate(at: speed) >= speed)
            #expect(Double(PauseSkip.rate(at: speed)) * 0.25 < CreditsSkip.largestTick)
        }
    }

    @Test("The next pause is announced within a tick of it, and while in it")
    func upcoming() {
        let pauses = [10.0..<12.0, 30.0..<31.0]
        func next(_ position: Double, rate: Double = 1, stops: [Double] = []) -> Range<Double>? {
            PauseSkip.upcoming(at: position, rate: rate, pauses: pauses, stops: stops)
        }
        #expect(next(9) == nil)
        #expect(next(9, rate: 3) == 10..<12)
        #expect(next(9.7) == 10..<12)
        #expect(next(11) == 10..<12)
        #expect(next(11.9) == nil)
        #expect(next(29.8) == 30..<31)
    }

    @Test("A pause around credits about to be skipped, or where a sleep timer stops, plays as it is")
    func stops() {
        let pauses = [10.0..<12.0]
        #expect(PauseSkip.upcoming(at: 9.8, rate: 1, pauses: pauses, stops: [12.3]) == nil)
        #expect(PauseSkip.upcoming(at: 9.8, rate: 1, pauses: pauses, stops: [9.9]) == nil)
        #expect(PauseSkip.upcoming(at: 9.8, rate: 1, pauses: pauses, stops: [3, 40]) == 10..<12)
    }

    @Test("Listening time saved: the same stretch at two speeds")
    func saved() {
        #expect(PauseSkip.saved(over: 3, rate: 1, fast: 3) == 2)
        #expect(PauseSkip.saved(over: 0, rate: 1, fast: 3) == 0)
        #expect(PauseSkip.saved(over: 3, rate: 5, fast: 5) == 0)
    }
}
