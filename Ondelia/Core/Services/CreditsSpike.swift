#if DEBUG
import Foundation
import UIKit

/// A measuring tool, not a feature: recognises the stretches of the playing audiobook where
/// credits could be, and reports how fast that went, whether it kept going in the background,
/// what it cost in battery and what the classifier made of the words.
///
/// The numbers decide how much audio detection may analyse per audiobook, and whether it can
/// run while the listener plays with the screen off. Debug builds only; saves nothing.
@MainActor
@Observable
final class CreditsSpike {
    static let shared = CreditsSpike()

    private static let reportKey = "debug.creditsSpike.report"
    /// Generous on purpose: the spike is here to find out what a sensible cap is. The first run
    /// on a phone recognised 80 times faster than real time, so this is about two minutes of work.
    private static let cap: TimeInterval = 3 * 60 * 60

    private(set) var isRunning = false
    /// Kept across launches, so a run that ended with the screen off can still be read.
    private(set) var report = UserDefaults.standard.string(forKey: CreditsSpike.reportKey) ?? ""
    private var task: Task<Void, Never>?

    private init() {}

    func toggle() {
        if let task {
            task.cancel()
            return
        }
        task = Task {
            isRunning = true
            await run()
            isRunning = false
            task = nil
        }
    }

    private func note(_ line: String) {
        report += (report.isEmpty ? "" : "\n") + line
        UserDefaults.standard.set(report, forKey: Self.reportKey)
        Log.transcription.debug("🧪 CreditsSpike: \(line)")
    }

    private func run() async {
        report = ""
        let audio = GlobalAudioManager.shared
        guard let audiobook = audio.currentAudiobook, let tracks = audio.player?.tracks,
              let first = tracks.first, let last = tracks.last, first.url.isFileURL else {
            note("Play a downloaded audiobook first.")
            return
        }
        let chapters = audiobook.sortedChapters.map {
            CreditsCandidates.Chapter(title: $0.title ?? "", range: $0.startTime..<max($0.endTime, $0.startTime))
        }
        let duration = last.end
        let windows = CreditsCandidates.windows(chapters: chapters, duration: duration, cap: Self.cap)
        let language = TranscriptionRequest.storedLanguage(for: audiobook.id)
        let resolved = await SpeechTranscriptionManager.resolvedLocale(for: first.url, preferred: language)
        guard let locale = resolved else {
            note("No recognition language for this audiobook.")
            return
        }
        let metadata = CreditsClassifier.Metadata(
            title: audiobook.title,
            author: audiobook.author,
            narrator: audiobook.narrator
        )

        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryBefore = UIDevice.current.batteryLevel
        let power = ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"
        let planned = windows.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        note([
            "\(windows.count) windows",
            "\(Self.clock(planned)) of \(Self.clock(duration))",
            "\(chapters.count) chapters",
            "\(tracks.count) tracks",
            locale.identifier,
            "low power \(power)"
        ].joined(separator: ", "))

        var audioTotal: TimeInterval = 0
        var wallTotal: TimeInterval = 0
        var spans: [CreditsSpan] = []
        for window in windows {
            if Task.isCancelled {
                note("Stopped.")
                break
            }
            let name = "\(Self.clock(window.lowerBound))–\(Self.clock(window.upperBound))"
            let begun = Date()
            let stateBefore = Self.appState
            do {
                let words = try await recognise(window, in: tracks, locale: locale)
                let wall = Date().timeIntervalSince(begun)
                let length = window.upperBound - window.lowerBound
                audioTotal += length
                wallTotal += wall
                let found = CreditsClassifier.spans(
                    in: words,
                    window: window,
                    edges: chapters.map(\.range.lowerBound),
                    titled: chapters.filter { CreditsCandidates.hintsAtCredits($0.title) }.map {
                        CreditsClassifier.Titled(range: $0.range, kind: CreditsCandidates.kind(ofTitle: $0.title))
                    },
                    metadata: metadata,
                    duration: duration
                )
                spans += found
                let speed = Self.decimal(length / max(wall, 0.01))
                let playing = audio.player?.isPlaying == true ? "yes" : "no"
                note([
                    "\(name): \(Int(length)) s in \(Self.decimal(wall)) s (\(speed)×)",
                    "\(words.count) words",
                    "\(found.count) spans",
                    "app \(stateBefore)→\(Self.appState)",
                    "thermal \(Self.thermal)",
                    "playing \(playing)"
                ].joined(separator: ", "))
            } catch is CancellationError {
                note("Stopped.")
                break
            } catch {
                note("\(name): failed, \(error)")
            }
        }

        for span in spans {
            let range = "\(Self.clock(span.start))–\(Self.clock(span.end))"
            note("\(span.kind.rawValue) \(range), confidence \(Self.decimal(span.confidence))")
        }
        let batteryAfter = UIDevice.current.batteryLevel
        let battery = batteryBefore >= 0 && batteryAfter >= 0
            ? "\(Int((batteryBefore * 100).rounded()))%→\(Int((batteryAfter * 100).rounded()))%"
            : "unknown"
        let speed = Self.decimal(audioTotal / max(wallTotal, 0.01))
        note("Total: \(Self.clock(audioTotal)) of audio in \(Self.clock(wallTotal)) (\(speed)×), battery \(battery)")
    }

    /// The words of one window on the audiobook's timeline, across every file it spans.
    private func recognise(
        _ window: Range<TimeInterval>,
        in tracks: [AudiobookTrack],
        locale: Locale
    ) async throws -> [CreditsClassifier.Word] {
        var words: [CreditsClassifier.Word] = []
        for track in tracks where track.end > window.lowerBound && track.start < window.upperBound {
            let start = max(window.lowerBound, track.start) - track.start
            let end = min(window.upperBound, track.end) - track.start
            guard end > start else { continue }
            let segments = try await SpeechTranscriptionManager.recogniseForDetection(
                url: track.url,
                start: start,
                end: end,
                locale: locale
            )
            words += segments.map {
                CreditsClassifier.Word(text: $0.text, start: $0.start + track.start, end: $0.end + track.start)
            }
        }
        return words
    }

    private static var appState: String {
        switch UIApplication.shared.applicationState {
        case .active: "active"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }

    private static var thermal: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    private static func decimal(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }
}
#endif
