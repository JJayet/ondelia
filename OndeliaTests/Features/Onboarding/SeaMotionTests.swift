import Foundation
import Testing
@testable import Isora

/// The sea of the first launch, frame by frame.
@MainActor
struct SeaMotionTests {
    private let palette = AccentColor.teal.palette(dark: true)
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    /// Plays `seconds` at 60 frames a second and returns the last frame.
    private func play(
        _ motion: SeaMotion, _ pose: SeaPose, from: TimeInterval, for seconds: TimeInterval,
        palette: Palette? = nil, coverCount: Int = 3
    ) -> SeaFrame {
        var frame = motion.frame(
            at: start + from, pose: pose, palette: palette ?? self.palette, coverCount: coverCount
        )
        for step in 1...Int(seconds * 60) {
            frame = motion.frame(
                at: start + from + Double(step) / 60, pose: pose, palette: palette ?? self.palette, coverCount: coverCount
            )
        }
        return frame
    }

    @Test("The first frame is the design's: the sea low, the book whole, the colours in place")
    func firstFrame() {
        let frame = SeaMotion().frame(at: start, pose: .open, palette: palette, coverCount: 0)
        #expect(frame.level == 0)
        #expect(frame.scale == 1)
        #expect(frame.showsBook)
        #expect(frame.sky == palette.sky)
        #expect(frame.color(ofLayer: 0) == palette.sea[0])
        #expect(frame.color(ofLayer: SeaFrame.layerCount - 1) == palette.sea[4])
    }

    @Test("A step raises the sea over a few seconds, not at once")
    func rises() {
        let motion = SeaMotion()
        _ = play(motion, .open, from: 0, for: 1)
        let early = play(motion, .choosing, from: 1, for: 0.1)
        #expect(early.level < 0 && early.level > -100)
        let settled = play(motion, .choosing, from: 1.1, for: 4)
        #expect(abs(settled.level + 196) < 1)
        #expect(abs(settled.scale - 0.68) < 0.01)
    }

    @Test("The covers come up one after the other once the book has gone, and only those there are")
    func covers() {
        let motion = SeaMotion()
        _ = play(motion, .finding, from: 0, for: 1)
        let early = play(motion, .arrived, from: 1, for: 0.55, coverCount: 2)
        #expect(early.rise[0] > 0)
        #expect(early.rise[1] == 0)
        let settled = play(motion, .arrived, from: 1.55, for: 4, coverCount: 2)
        #expect(!settled.showsBook)
        #expect(settled.rise[0] > 0.99)
        #expect(settled.rise[1] > 0.99)
        #expect(settled.rise[2] == 0)
    }

    @Test("A new colour reaches the sky before the front of the sea")
    func recolors() {
        let motion = SeaMotion()
        let coral = AccentColor.coral.palette(dark: true)
        _ = play(motion, .choosing, from: 0, for: 1)
        let early = play(motion, .choosing, from: 1, for: 0.15, palette: coral)
        #expect(early.sky != palette.sky)
        #expect(early.color(ofLayer: SeaFrame.layerCount - 1) == palette.sea[4])
        let settled = play(motion, .choosing, from: 1.15, for: 4, palette: coral)
        #expect(abs(settled.sky.rgb.x - coral.sky.rgb.x) < 0.01)
    }

    @Test("Back from the background, the sea goes on from where it was")
    func pauses() {
        let motion = SeaMotion()
        let before = play(motion, .open, from: 0, for: 1)
        let after = motion.frame(at: start + 3600, pose: .open, palette: palette, coverCount: 0)
        #expect(after.time - before.time <= 0.051)
    }

    @Test("With Reduce Motion each step lands at once and nothing moves on its own")
    func still() {
        let motion = SeaMotion()
        _ = motion.frame(at: start, pose: .open, palette: palette, coverCount: 0, isStill: true)
        let frame = motion.frame(at: start, pose: .arrived, palette: palette, coverCount: 1, isStill: true)
        #expect(abs(frame.level + 6) < 0.01)
        #expect(!frame.showsBook)
        #expect(frame.rise[0] > 0.99)
        #expect(frame.time == 0)
    }

    @Test("The first book is in front, and no more than three show")
    func places() {
        #expect(CoverPlace.places(for: 0).isEmpty)
        for count in 1...3 {
            let places = CoverPlace.places(for: count)
            #expect(places.count == count)
            #expect(places.first?.turn == places.map(\.turn).max())
        }
        #expect(CoverPlace.places(for: 12).count == 3)
    }
}
