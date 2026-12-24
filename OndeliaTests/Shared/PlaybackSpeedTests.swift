import Foundation
import Testing
@testable import Isora

@Suite("Playback speeds")
struct PlaybackSpeedTests {
    @Test("Small steps stay on the grid and in the range, however many are taken")
    func steps() {
        var speed: Float = 1
        for _ in 0..<7 { speed = PlaybackSpeed.stepped(speed, by: 1) }
        #expect(speed == 1.35)
        for _ in 0..<100 { speed = PlaybackSpeed.stepped(speed, by: 1) }
        #expect(speed == 3)
        for _ in 0..<100 { speed = PlaybackSpeed.stepped(speed, by: -1) }
        #expect(speed == 0.5)
    }

    @Test("A speed between two choices is listed in its place")
    func listed() {
        #expect(PlaybackSpeed.choices(including: 1.25) == PlaybackSpeed.choices)
        #expect(PlaybackSpeed.choices(including: 1.1).prefix(4) == [0.75, 1, 1.1, 1.25])
        #expect(PlaybackSpeed.choices(including: 0) == PlaybackSpeed.choices)
    }

    @Test("The next choice is the neighbour, also from between two and at the ends")
    func neighbours() {
        #expect(PlaybackSpeed.choice(from: 1, by: 1) == 1.25)
        #expect(PlaybackSpeed.choice(from: 1.1, by: 1) == 1.25)
        #expect(PlaybackSpeed.choice(from: 1.1, by: -1) == 1)
        #expect(PlaybackSpeed.choice(from: 3, by: 1) == 3)
        #expect(PlaybackSpeed.choice(from: 0.5, by: -1) == 0.5)
        #expect(PlaybackSpeed.choice(from: 0.5, by: 1) == 0.75)
    }
}
