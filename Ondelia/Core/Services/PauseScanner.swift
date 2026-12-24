import Accelerate
import AVFoundation

/// Reads the loudness of an audio file to find the pauses in it.
enum PauseScanner {
    private static let chunk: AVAudioFrameCount = 32_768

    /// The pauses between `start` and `end`, in seconds of the file. Runs off the main actor,
    /// at a good hundred times the speed of listening.
    nonisolated static func pauses(
        in url: URL, from start: TimeInterval, to end: TimeInterval
    ) async throws -> [Range<TimeInterval>] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let last = min(AVAudioFramePosition(end * format.sampleRate), file.length)
        let first = max(AVAudioFramePosition(start * format.sampleRate), 0)
        guard first < last, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return [] }
        file.framePosition = first

        let window = max(Int(format.sampleRate * PauseFinder.window), 1)
        var finder = PauseFinder()
        var pauses: [Range<TimeInterval>] = []
        while file.framePosition < last {
            try Task.checkCancellation()
            let position = file.framePosition
            try file.read(into: buffer, frameCount: AVAudioFrameCount(min(AVAudioFramePosition(chunk), last - position)))
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData else { break }
            let length = Int(buffer.frameLength)
            for offset in stride(from: 0, to: length, by: window) {
                let level = level(of: samples, channels: Int(format.channelCount), from: offset, count: min(window, length - offset))
                let time = Double(position + AVAudioFramePosition(offset)) / format.sampleRate
                if let pause = finder.add(level: level, at: time) { pauses.append(pause) }
            }
        }
        if let pause = finder.end(at: Double(file.framePosition) / format.sampleRate) { pauses.append(pause) }
        return pauses
    }

    /// RMS of the loudest channel. The processing format is never interleaved.
    private static func level(
        of samples: UnsafePointer<UnsafeMutablePointer<Float>>, channels: Int, from offset: Int, count: Int
    ) -> Float {
        (0..<channels).reduce(0) { loudest, channel in
            var level: Float = 0
            vDSP_rmsqv(samples[channel] + offset, 1, &level, vDSP_Length(count))
            return max(loudest, level)
        }
    }
}
