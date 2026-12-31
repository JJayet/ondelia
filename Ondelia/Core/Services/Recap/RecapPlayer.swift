import Foundation
import LibraryModels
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
        /// Its last word was said.
        case ended
        case failed(RecapFailure)
    }

    /// The audiobook whose recap this is. Nil when none is being played.
    private(set) var audiobook: AudiobookModel?
    private(set) var state = State.preparing
    /// What there is of it: the end may still be on its way.
    private(set) var recap: Recap?
    /// The last sentence there is was said, and the next one is being written.
    private(set) var isWaiting = false
    /// The sentence being said, and how many of its characters were.
    private(set) var index = 0
    private(set) var spoken = 0
    private(set) var length = RecapLength.brief
    /// Its page is open in the app, rather than on a screen that comes up for it.
    private(set) var isInPage = false
    /// It is on screen, one way or the other: the end shows for a moment before the audiobook goes on.
    @ObservationIgnored var isOnScreen = false
    /// The listener is reading something else of the page: the audiobook waits to be asked.
    @ObservationIgnored var isHeld = false
    /// The last one ended with the audiobook going on, not with the listener closing it.
    private(set) var wentOn = false
    /// The one that just ended, to be heard again for a few minutes.
    private(set) var replayable: UUID?

    static let lastWord: Duration = .milliseconds(1_100)
    static let replayWindow: Duration = .seconds(5 * 60)
    /// How long the previous track is still the recap. Later, that button is the audiobook's own again.
    static let previousTrackWindow: TimeInterval = 30

    @ObservationIgnored private let audio: any RecapStage
    @ObservationIgnored private let notes: ChapterNotes
    @ObservationIgnored private let voice: any RecapVoice
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var opening: Task<Void, Never>?
    /// The last word was said, and the audiobook is about to go on.
    @ObservationIgnored private(set) var closing: Task<Void, Never>?
    private var isWhole = false
    @ObservationIgnored private var forgetting: Task<Void, Never>?
    @ObservationIgnored private var last: Recap?
    @ObservationIgnored private var endedAt = Date.distantPast
    @ObservationIgnored var wasInterrupted = false
    /// How many were begun: whoever waits for one is not to take the next for it.
    @ObservationIgnored private var begun = 0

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

    /// Until its end is written, it is as long as most are.
    var duration: TimeInterval {
        guard let recap else { return 0 }
        return isWhole ? recap.duration : max(recap.duration, Recap.usualDuration(length))
    }

    /// What is left to say, to the sentence.
    var timeLeft: TimeInterval {
        guard let recap else { return 0 }
        return duration - recap.duration + recap.timeLeft(from: index)
    }

    /// How much of the sentence being said was.
    var fraction: Double {
        guard let recap, recap.sentences.indices.contains(index) else { return 0 }
        return isWaiting ? 1 : Double(spoken) / Double(max(recap.sentences[index].utf16.count, 1))
    }

    // MARK: - Playing

    /// Says the recap of `audiobook`, from one of its sentences. One that was not ready is said while it is written.
    func start(_ audiobook: AudiobookModel, _ length: RecapLength = .brief, at first: Int = 0, inPage: Bool = false) {
        begin(audiobook, inPage: inPage)
        (self.length, index) = (length, first)
        following = Task {
            // Gone back while it is written, the listener gets another.
            for await draft in Observations({ [notes] in notes.draft(length, of: audiobook) }) {
                guard !Task.isCancelled else { return }
                if let draft, !isWhole { follow(draft, isWhole: false) }
            }
        }
        preparing = Task {
            let result: Result<Recap, any Error>
            do { result = .success(try await notes.tell(length, of: audiobook)) } catch { result = .failure(error) }
            guard !Task.isCancelled else { return }
            following?.cancel()
            switch result {
            case .success(let recap): follow(recap, isWhole: true)
            case .failure(let error):
                // Cut short after its beginning, it ends there.
                guard let recap else {
                    state = .failed(error as? RecapFailure ?? .unwritable)
                    return
                }
                follow(recap, isWhole: true)
            }
        }
    }

    /// The same for whoever asks without a screen, by voice: returns once it is being said, or throws why it is not.
    /// Asked for again meanwhile, the first one has nothing left to say.
    func tell(_ audiobook: AudiobookModel, _ length: RecapLength) async throws {
        start(audiobook, length)
        let mine = begun
        await preparing?.value
        guard mine == begun else { return }
        // The voice waits for the sound to be turned on.
        await opening?.value
        guard mine == begun, isActive(for: audiobook), case .failed(let failure) = state else { return }
        end()
        throw failure
    }

    /// The same one again, from its start, after it ended.
    func replay() {
        guard let last, let audiobook = audio.currentAudiobook, audiobook.id == replayable else { return }
        let length = length
        begin(audiobook, inPage: false)
        self.length = length
        // Skipped before its end was written, it has one by now.
        let ready = notes.told(length, of: audiobook).flatMap { $0.sentences.starts(with: last.sentences) ? $0 : nil }
        follow(ready ?? last, isWhole: true)
    }

    /// A play from headphones, a car or the lock screen: the recap first, when the listener chose that and it
    /// is there. Returns false when the audiobook is to play right away.
    func startsInstead(of audiobook: AudiobookModel?) -> Bool {
        guard RecapPlan.startsAlone, !isActive, let audiobook, let recap = notes.recapAtOnce(of: audiobook) else { return false }
        begin(audiobook, inPage: false)
        length = .brief
        follow(recap, isWhole: true)
        return true
    }

    /// Whether the track before what plays is the recap.
    var isPreviousTrack: Bool {
        replayable != nil && replayable == audio.currentAudiobook?.id
            && Date().timeIntervalSince(endedAt) < Self.previousTrackWindow
    }

    private func begin(_ audiobook: AudiobookModel, inPage: Bool) {
        end()
        begun += 1
        forgetReplay()
        audio.openForRecap(audiobook)
        self.audiobook = audiobook
        state = .preparing
        isInPage = inPage
        wentOn = false
        audio.recapDidChange()
    }

    /// Says `new` from its start, or goes on with it when it is more of what is being said.
    private func follow(_ new: Recap, isWhole: Bool) {
        let isMore = recap.map { new.sentences.starts(with: $0.sentences) } ?? false
        (recap, self.isWhole) = (new, isWhole)
        guard isMore else {
            isWaiting = false
            opening?.cancel()
            opening = Task {
                await audio.activateAudioSession()
                if !Task.isCancelled { say(min(index, max(new.sentences.count - 1, 0))) }
            }
            return
        }
        audio.recapDidChange()
        if isWaiting, state == .speaking { forward() }
    }

    private func say(_ index: Int) {
        guard let recap, recap.sentences.indices.contains(index) else { return }
        stopClosing()
        (self.index, spoken) = (index, 0)
        isWaiting = false
        state = .speaking
        voice.say(recap.sentences[index], in: recap.language) { [weak self] in
            self?.spoken = $0
        } onEnd: { [weak self] in
            self?.forward()
        }
        audio.recapDidChange()
    }

    // MARK: - Controls

    func toggle() {
        switch state {
        case .speaking: pause()
        case .ended: say(0)
        default: resume()
        }
    }

    func pause() {
        // Asked for during a call, it is there to stay.
        wasInterrupted = false
        stopClosing()
        guard state == .speaking else { return }
        voice.pause()
        state = .paused
        audio.recapDidChange()
    }

    func resume() {
        if state == .ended { goOnWithBook() }
        guard state == .paused else { return }
        state = .speaking
        if isWaiting { forward() } else { voice.resume() }
        audio.recapDidChange()
    }

    func go(to index: Int) { say(index) }

    func back() { say(max(0, index - 1)) }

    /// The next sentence, once it is written; after the last one, the audiobook.
    func forward() {
        guard let recap else { return }
        if index + 1 < recap.sentences.count {
            say(index + 1)
        } else if !isWhole {
            isWaiting = true
        } else if !isOnScreen {
            goOnWithBook()
        } else {
            state = .ended
            audio.recapDidChange()
            closing = Task {
                try? await Task.sleep(for: Self.lastWord)
                guard !Task.isCancelled else { return }
                closing = nil
                if !isHeld { goOnWithBook() }
            }
        }
    }

    private func stopClosing() {
        closing?.cancel()
        closing = nil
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
        for task in [preparing, following, opening, closing] { task?.cancel() }
        voice.stop()
        (audiobook, recap, index, spoken, isInPage, wasInterrupted) = (nil, nil, 0, 0, false, false)
        (isWaiting, isWhole) = (false, false)
        audio.recapDidChange()
    }

    private func forgetReplay() {
        forgetting?.cancel()
        (last, replayable) = (nil, nil)
    }
}
