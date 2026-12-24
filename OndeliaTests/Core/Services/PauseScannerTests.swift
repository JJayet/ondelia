import AVFoundation
import Foundation
import Testing
@testable import Isora

/// Against a generated file: a tone, two seconds of silence, the tone again.
@Suite("Pauses in an audio file")
struct PauseScannerTests {
    private func writeFile(to url: URL) throws {
        let sampleRate = 22_050.0
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let frames = AVAudioFrameCount(sampleRate * 6)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let channels = try #require(buffer.floatChannelData)
        for frame in 0..<Int(frames) {
            let time = Double(frame) / sampleRate
            let value = (2..<4).contains(time) ? 0 : Float(sin(2 * Double.pi * 440 * time)) * 0.5
            // The voice may be on one side only.
            channels[0][frame] = 0
            channels[1][frame] = value
        }
        try file.write(from: buffer)
    }

    @Test("The silence is found where it is, from wherever the reading starts")
    func finds() async throws {
        let url = URL.temporaryDirectory.appending(path: "pauses-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeFile(to: url)

        for start in [0.0, 1.0] {
            let found = try await PauseScanner.pauses(in: url, from: start, to: 60)
            #expect(found.count == 1)
            let pause = try #require(found.first)
            #expect(abs(pause.lowerBound - (2 + PauseFinder.leadIn)) < 0.05)
            #expect(abs(pause.upperBound - (4 - PauseFinder.leadOut)) < 0.05)
        }
        #expect(try await PauseScanner.pauses(in: url, from: 4.5, to: 60).isEmpty)
        #expect(try await PauseScanner.pauses(in: url, from: 90, to: 120).isEmpty)
    }

    @Test("What cannot be read says so")
    func unreadable() async {
        await #expect(throws: (any Error).self) {
            try await PauseScanner.pauses(in: URL.temporaryDirectory.appending(path: "none.m4a"), from: 0, to: 60)
        }
    }
}
