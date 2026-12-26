import Foundation
import LibraryModels
import MediaPlayer
import Observation

/// What plays the audiobook around its recap: `GlobalAudioManager`, or a stand-in under test.
@MainActor
protocol RecapStage: AnyObject {
    var currentAudiobook: AudiobookModel? { get }
    /// Opens `audiobook` where it is, silent.
    func openForRecap(_ audiobook: AudiobookModel)
    func activateAudioSession() async
    func startPlaybackAfterOpeningBook()
    /// The recap started, stopped or moved on.
    func recapDidChange()
}

/// Reads "Previously…" out loud, then lets the audiobook go on from where it was.
///
/// The audiobook stays loaded and paused meanwhile, so the lock screen, the headphones and the car drive
/// the recap as a track before it: next skips it, previous goes back.
@MainActor
@Observable
final class RecapPlayer {
    static let shared = RecapPlayer()

    enum State: Equatable {
        case preparing, speaking, paused
        case failed(RecapFailure)
    }

    /// The audiobook whose recap this is. Nil when none is being played.
    private(set) var audiobook: AudiobookModel?
    private(set) var state = State.preparing
    private(set) var recap: Recap?
    /// The sentence being said.
    private(set) var index = 0
    /// Shown in the audiobook's own page, in place of what is beside it, and not on a screen of its own.
    private(set) var isInPage = false
    /// The last one ended with the audiobook going on, not with the listener closing it.
    private(set) var wentOn = false
    /// The one that just ended, to be heard again for a few minutes.
    private(set) var replayable: UUID?

    static let replayWindow: Duration = .seconds(5 * 60)
    /// How long the previous track is still the recap. Later, that button is the audiobook's own again.
    static let previousTrackWindow: TimeInterval = 30

    @ObservationIgnored private let audio: any RecapStage
    @ObservationIgnored private let notes: ChapterNotes
    @ObservationIgnored private let voice: any RecapVoice
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var forgetting: Task<Void, Never>?
    @ObservationIgnored private var last: Recap?
    @ObservationIgnored private var endedAt = Date.distantPast
    @ObservationIgnored private var wasInterrupted = false

    init(
        audio: any RecapStage = GlobalAudioManager.shared, notes: ChapterNotes = .shared,
        voice: any RecapVoice = SystemRecapVoice()
    ) {
        self.audio = audio
        self.notes = notes
        self.voice = voice
    }

    var isActive: Bool { audiobook != nil }

    func isActive(for audiobook: AudiobookModel) -> Bool { self.audiobook?.id == audiobook.id }

    /// What is left to say, to the sentence.
    var timeLeft: TimeInterval { recap?.timeLeft(from: index) ?? 0 }

    var fraction: Double {
        guard let recap, recap.duration > 0 else { return 0 }
        return 1 - timeLeft / recap.duration
    }

    // MARK: - Playing

    /// Says the recap of `audiobook`, which is written first if it was not ready.
    func start(_ audiobook: AudiobookModel, inPage: Bool = false) {
        begin(audiobook, inPage: inPage)
        preparing = Task {
            do {
                let recap = try await notes.recap(of: audiobook)
                guard !Task.isCancelled else { return }
                await play(recap)
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error as? RecapFailure ?? .unwritable)
            }
        }
    }

    /// The same one again, from its start, after it ended.
    func replay() {
        guard let last, let audiobook = audio.currentAudiobook, audiobook.id == replayable else { return }
        begin(audiobook, inPage: false)
        preparing = Task { await play(last) }
    }

    /// A play from headphones, a car or the lock screen: the recap first, when the listener chose that and it
    /// is there. Returns false when the audiobook is to play right away.
    func startsInstead(of audiobook: AudiobookModel?) -> Bool {
        guard RecapPlan.startsAlone, !isActive, let audiobook, let recap = notes.recapAtOnce(of: audiobook) else { return false }
        begin(audiobook, inPage: false)
        preparing = Task { await play(recap) }
        return true
    }

    /// Whether the track before what plays is the recap.
    var isPreviousTrack: Bool {
        replayable != nil && replayable == audio.currentAudiobook?.id
            && Date().timeIntervalSince(endedAt) < Self.previousTrackWindow
    }

    private func begin(_ audiobook: AudiobookModel, inPage: Bool) {
        end()
        forgetReplay()
        audio.openForRecap(audiobook)
        self.audiobook = audiobook
        state = .preparing
        isInPage = inPage
        wentOn = false
        audio.recapDidChange()
    }

    private func play(_ recap: Recap) async {
        await audio.activateAudioSession()
        guard !Task.isCancelled else { return }
        self.recap = recap
        say(0)
    }

    private func say(_ index: Int) {
        guard let recap, recap.sentences.indices.contains(index) else { return }
        self.index = index
        state = .speaking
        voice.say(recap.sentences[index], in: recap.language) { [weak self] in self?.forward() }
        audio.recapDidChange()
    }

    // MARK: - Controls

    func toggle() { state == .speaking ? pause() : resume() }

    func pause() {
        guard state == .speaking else { return }
        voice.pause()
        state = .paused
        audio.recapDidChange()
    }

    func resume() {
        guard state == .paused else { return }
        voice.resume()
        state = .speaking
        audio.recapDidChange()
    }

    func go(to index: Int) { say(index) }

    func back() { say(max(0, index - 1)) }

    /// The next sentence; after the last one, the audiobook.
    func forward() {
        guard let recap else { return }
        if index + 1 < recap.sentences.count { say(index + 1) } else { goOnWithBook() }
    }

    /// The end of it, or enough of it: the audiobook goes on.
    func goOnWithBook() {
        guard let audiobook else { return }
        if let recap {
            (last, replayable, endedAt) = (recap, audiobook.id, Date())
            forgetting = Task {
                try? await Task.sleep(for: Self.replayWindow)
                if !Task.isCancelled { forgetReplay() }
            }
        }
        end()
        wentOn = true
        audio.startPlaybackAfterOpeningBook()
    }

    /// Stops it and leaves the audiobook paused where it was, or to whoever plays it.
    func end() {
        guard audiobook != nil else { return }
        preparing?.cancel()
        voice.stop()
        (audiobook, recap, index, isInPage, wasInterrupted) = (nil, nil, 0, false, false)
        audio.recapDidChange()
    }

    private func forgetReplay() {
        forgetting?.cancel()
        (last, replayable) = (nil, nil)
    }

    // MARK: - What the system does

    /// A call, or headphones pulled out. Returns whether it was the recap that had to stop.
    func interrupt(resumes: Bool) -> Bool {
        guard isActive else { return false }
        // Not a word was said yet: it would start in the middle of the call.
        guard state != .preparing else {
            end()
            return true
        }
        wasInterrupted = resumes && state == .speaking
        pause()
        return true
    }

    func interruptionEnded() {
        guard wasInterrupted else { return }
        wasInterrupted = false
        resume()
    }

    /// Laid over the audiobook's own entry on the lock screen while the recap is what plays.
    var nowPlayingInfo: [String: Any]? {
        guard isActive else { return nil }
        let duration = recap?.duration ?? 0
        return [
            MPMediaItemPropertyTitle: NSLocalizedString("Previously…", comment: "The spoken recap of an audiobook, before it goes on"),
            MPMediaItemPropertyArtist: audiobook?.title ?? "",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: duration - timeLeft,
            MPNowPlayingInfoPropertyPlaybackRate: state == .speaking ? 1.0 : 0.0
        ]
    }
}
