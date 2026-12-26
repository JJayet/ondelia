import Foundation
import LibraryModels
import Playback
import SwiftUI
import MediaPlayer

@MainActor
@Observable
final class GlobalAudioManager {
    static let shared = GlobalAudioManager()

    var currentAudiobook: AudiobookModel?
    /// The one player. Nil until a book is loaded.
    var player: AudiobookPlayer?
    var isLoading = false
    var isReady = false
    var playbackState: PlaybackState = .stopped
    var sleepTimeRemaining: TimeInterval = 0

    /// Derived rather than assigned. As a stored flag it drifted: `stopPlayback` cleared it,
    /// but the tab accessory keyed off `currentAudiobook`, so the mini player stayed up.
    var showMiniPlayer: Bool { currentAudiobook != nil && playbackState != .stopped }

    /// Playing, but waiting for data, as a streamed book does on a slow network.
    var isBuffering: Bool { player?.isBuffering ?? false }

    var sleepTimer: Timer?
    /// Position in the book an "end of chapter" timer is counting towards. Nil for a plain
    /// timed sleep, which counts wall-clock seconds instead.
    var sleepChapterEnd: TimeInterval?
    @ObservationIgnored let sleepShake = SleepShakeMonitor()
    /// Writes the playback position to the library while a book plays. See `+Progress`.
    var progressTimer: Timer?
    /// When the position was last written to the library, and the chapter it was in.
    @ObservationIgnored var lastProgressSave = Date.distantPast
    @ObservationIgnored var savedChapter: Int?
    /// The chapter playback was in at the last tick. The one saved can be a minute behind.
    @ObservationIgnored var reachedChapter: Int?
    /// Where the playing book has got to since that write, as of the last tick. Nil when the
    /// library is up to date. See `AudiobookModel.latestPosition`.
    var unsavedPosition: TimeInterval?
    @ObservationIgnored var hasRestoredCheckpoint = false
    /// Whether playback reached the position by playing. False from a load, a seek or a skip until
    /// it plays on, however often the position is written meanwhile. See `persistProgress`.
    @ObservationIgnored var hasPlayedToPosition = false
    /// Seconds heard that the listening log has not been told about. See `+Progress`.
    @ObservationIgnored var unloggedListening: TimeInterval = 0
    /// Where in the audiobook that was heard, from its first second to its last.
    @ObservationIgnored var unloggedStretch: (start: TimeInterval, end: TimeInterval)?
    /// Where the book stood when it opened ahead of its server's answer, until that comes.
    @ObservationIgnored var openedBeforePull: TimeInterval?
    /// When a streamed book last recovered by itself, so one that keeps failing stops trying.
    @ObservationIgnored var lastRecovery: Date?
    var pendingAutoplay = false
    /// Where a transport request wants the book, when it arrived before the player existed.
    /// Cleared by the load that honours it. See `loadAudiobook` and `seek`.
    var pendingSeek: TimeInterval?
    var loadTask: Task<Void, Never>?
    /// Where the last sizeable seek started, while the player still offers to go back. See `+UndoSeek`.
    var undoSeekOrigin: TimeInterval?
    var undoSeekTask: Task<Void, Never>?
    /// The credits the last automatic skip passed, while its undo is on offer. See `+Credits`.
    var skippedCredits: SkippedCredits?
    /// Credits to play through: the listener seeked into them, or came back after a skip.
    var heldCredits: Set<CreditsSpan.ID> = []
    /// Whether the open book has yet to be played, which is when its credits are looked for:
    /// the one opened at launch may never be. See `resumePlayback`.
    @ObservationIgnored var awaitsCreditsScan = false
    /// The jump over credits about to start, from the tick that saw them coming.
    var creditsJump: Task<Void, Never>?
    let pauseSkipper = PauseSkipper()
    /// Ondelia's own volume, on a Mac: other sounds keep theirs. Elsewhere it stays at 1, and the
    /// device's buttons do it.
    var volume: Double = UserDefaults.standard.object(forKey: GlobalAudioManager.volumeKey) as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(volume, forKey: Self.volumeKey)
            player?.volume = Float(volume)
        }
    }

    // Session and remote controls are process-wide; see `+AudioSession` and `+RemoteCommands`.
    var hasActivatedAudioSession = false
    /// Set by a load that left the session off (the book opened at launch), so the first play
    /// turns it on. Until then other apps' audio plays on. See `resumePlayback`.
    var audioSessionDeferred = false
    var wasPlayingBeforeInterruption = false
    var sessionObservers: [any NSObjectProtocol] = []
    /// `addTarget` hands back an opaque token, so `Any` is what there is to keep.
    var remoteCommandTargets: [(command: MPRemoteCommand, target: Any)] = []

    /// Settings key: a book that plays to its end is deleted from the library.
    static let deleteOnCompletionKey = "playback.deleteOnCompletion"
    /// Settings key, set from the player: its bar and the lock screen's span the book, not the chapter.
    static let scrubsBookKey = "player.scrubsBook"
    static let volumeKey = "player.volume"

    enum PlaybackState {
        case stopped
        case loading
        case playing
        case paused
        case failed
    }

    private init() {
        observeAudioSession()
        setupRemoteCommands()
    }

    // MARK: - Loading

    /// `activatesSession` off opens the book without taking audio from other apps; the first
    /// play activates the session instead.
    func loadAudiobook(_ audiobook: AudiobookModel, activatesSession: Bool = true) {
        // Do not start a second load for the same book while its player is being prepared.
        if let current = currentAudiobook, current.id == audiobook.id, isLoading || player != nil {
            Log.audio.debug("🎵 GlobalAudioManager: Already loaded \(audiobook.title ?? "Unknown")")
            if !isLoading {
                playbackState = isPlaying() ? .playing : .paused
            }
            return
        }

        Log.audio.debug("🎵 GlobalAudioManager: Loading \(audiobook.title ?? "Unknown")")

        // The recap of the audiobook being left.
        RecapPlayer.shared.end()
        if currentAudiobook != nil, player != nil {
            persistProgress()
        }
        // After that write, which says whether the book being left is under way. At launch, when
        // the book in progress opens by itself, nothing is left and Up Next stays as it is.
        if let currentAudiobook {
            PlayQueue.shared.interrupt(currentAudiobook, with: audiobook)
        } else if activatesSession {
            PlayQueue.shared.remove(audiobook)
        }
        logListening()
        // Before the position is read: after a crash, Siri can open a book ahead of the app's screen.
        restoreCheckpoint()

        // A newer request supersedes whatever is still loading.
        loadTask?.cancel()
        // Else the old book's save timer ticks on over this one, loaded but paused.
        stopProgressPersistence()
        teardownPlayer()
        clearUndoSeek()
        // An end-of-chapter timer counts towards a position in the book being replaced.
        if sleepChapterEnd != nil { cancelSleepTimer() }

        currentAudiobook = audiobook
        unsavedPosition = nil
        isLoading = true
        isReady = false
        playbackState = .loading
        pendingAutoplay = false
        pendingSeek = nil
        openedBeforePull = nil
        audioSessionDeferred = !activatesSession && !hasActivatedAudioSession

        loadTask = Task { [weak self] in
            guard let self else { return }
            let interval = Log.signposter.beginInterval("Open audiobook")
            var isOpening = true
            // Superseded, it ends here.
            defer { if isOpening { Log.signposter.endInterval("Open audiobook", interval) } }
            if activatesSession { await self.activateAudioSession() }
            guard !Task.isCancelled else { return }
            // The server's position first, when it is newer: `finishLoad` seeks to the stored one.
            let pull = Task<Void, Never> { await AudiobookShelfService.shared.pullProgress(for: audiobook) }
            if AudiobookManager.shared.hasFile(audiobook) {
                // Nothing else is needed from a server that is slow or out of reach.
                await Self.wait(for: pull, atMost: .milliseconds(500))
            } else {
                await pull.value
            }
            guard !Task.isCancelled else { return }
            let newPlayer = AudiobookPlayer()
            // A linked book with no file here plays from the server.
            let loaded = if let streamed = await AudiobookShelfService.shared.streamTracks(for: audiobook) {
                newPlayer.load(tracks: streamed)
            } else {
                await newPlayer.load(audiobook)
            }
            guard !Task.isCancelled else {
                newPlayer.tearDown()
                return
            }
            let opened = audiobook.currentPosition
            self.finishLoad(newPlayer, loaded: loaded, for: audiobook)
            Log.signposter.endInterval("Open audiobook", interval)
            isOpening = false
            // An answer that is still to come moves the player: see `ListenerState.Outbound.player`.
            guard loaded else { return }
            self.openedBeforePull = opened
            await pull.value
            guard !Task.isCancelled else { return }
            self.openedBeforePull = nil
        }
    }

    /// Waits until `task` is done, but no longer than `limit`. The task itself runs on.
    private static func wait(for task: Task<Void, Never>, atMost limit: Duration) async {
        let (waiting, done) = AsyncStream.makeStream(of: Void.self)
        Task {
            await task.value
            done.finish()
        }
        Task {
            try? await Task.sleep(for: limit)
            done.finish()
        }
        for await _ in waiting {}
    }

    /// Whether the player still stands where the book opened, give or take a few seconds of
    /// playing, with the server's answer yet to come. That answer then moves it even while it
    /// plays; once the listener has gone elsewhere, it does not.
    var awaitsServerPosition: Bool {
        guard let openedBeforePull, let player else { return false }
        return abs(player.currentTime - openedBeforePull) < AudiobookShelfService.pullGrace
    }

    private func finishLoad(_ newPlayer: AudiobookPlayer, loaded: Bool, for audiobook: AudiobookModel) {
        guard loaded else {
            newPlayer.tearDown()
            isLoading = false
            playbackState = .failed
            publishPlaybackSnapshot()
            return
        }

        newPlayer.onPlaybackEnded = { [weak self] in
            self?.handlePlaybackEnded()
        }
        newPlayer.onPlaybackFailed = { [weak self] in
            self?.handlePlaybackFailed()
        }
        newPlayer.onBufferingChanged = { [weak self] in
            self?.updateNowPlayingInfo()
        }
        newPlayer.onTick = { [weak self] previous, current in
            self?.countListening(from: previous, to: current)
            self?.skipCreditsIfEntered(from: previous, to: current)
            self?.shortenPauses()
        }
        heldCredits = []
        hasPlayedToPosition = false
        // As it is now: the listener may have moved it while the audiobook was loading.
        newPlayer.volume = Float(volume)
        player = newPlayer
        awaitsCreditsScan = true

        // A chapter or bookmark chosen while this book was still loading wins over the saved
        // position: it is the newer request of the two.
        if let target = pendingSeek {
            newPlayer.seek(to: target)
        } else if audiobook.currentPosition > 0 {
            newPlayer.seek(to: audiobook.currentPosition)
        }
        pendingSeek = nil
        applyStoredSpeed(for: audiobook)

        isLoading = false
        isReady = true
        playbackState = .paused
        setupNowPlayingInfo(for: audiobook)
        updateNowPlayingInfo()
        startPendingPlaybackIfNeeded()
        publishPlaybackSnapshot(reloadTimeline: true)
    }

    func startPendingPlaybackIfNeeded() {
        guard pendingAutoplay else { return }
        pendingAutoplay = false
        resumePlayback()
    }

    private func handlePlaybackEnded() {
        Log.audio.debug("✅ GlobalAudioManager: Reached the end of the book")
        playbackState = .paused
        // Before the book can be deleted below.
        logListening()
        let library = AudiobookManager.shared
        // A collection that chains its books names the next one; the play queue is the fallback.
        // Decided before the book can be deleted below, which would take it out of its collections.
        let chained = currentAudiobook.flatMap { library.nextEntry(after: $0) }
        // Read before the delete below, whose unload cancels the timer.
        let sleepsHere = sleepChapterEnd != nil
        if let audiobook = currentAudiobook {
            ListenerState.shared.apply(.finish, to: audiobook, from: .player)
            // Deleting unloads this player; the next book below still starts.
            if UserDefaults.standard.bool(forKey: Self.deleteOnCompletionKey) {
                library.deleteAudiobook(audiobook)
            }
        }
        playbackStateDidChange()
        // An end-of-chapter sleep timer in the last chapter counted to this very end.
        if sleepsHere {
            cancelSleepTimer()
            return
        }

        // Roll into the next book, the way a playlist does. `startPlaybackAfterOpeningBook`
        // plays as soon as the load finishes, via `pendingAutoplay`.
        switch chained {
        case .server(let item):
            // A server series' next volume: streaming it makes it join the Library first.
            AudiobookShelfService.shared.join(item) { next in
                self.loadAudiobook(next)
                self.startPlaybackAfterOpeningBook()
            }
        case .book(let next):
            loadAudiobook(next)
            startPlaybackAfterOpeningBook()
        case nil:
            if let next = PlayQueue.shared.popNext(from: library.audiobooks, where: { library.isPlayable($0) }) {
                loadAudiobook(next)
                startPlaybackAfterOpeningBook()
            }
        }
    }

    /// The file turned out to be unplayable once AVFoundation actually read it, or a stream
    /// broke off. Stop claiming it is playing: the lock screen keys off the state.
    ///
    /// A streamed book first tries once by itself. Its server forgets a playback session when
    /// it restarts or after a day and a half, and a new one is all that takes.
    private func handlePlaybackFailed() {
        Log.audio.error("❌ GlobalAudioManager: Playback failed")
        playbackState = .failed
        playbackStateDidChange()
        guard let audiobook = currentAudiobook, AudiobookShelfService.shared.canStream(audiobook),
              Self.mayRecover(lastRecovery: lastRecovery) else { return }
        lastRecovery = Date()
        retryPlayback()
    }

    /// Pure: whether a streamed book that just failed may try again without being asked.
    static func mayRecover(lastRecovery: Date?, now: Date = Date()) -> Bool {
        guard let lastRecovery else { return true }
        return now.timeIntervalSince(lastRecovery) > 60
    }

    /// Opens the book that failed again, from its files or a new session on its server, and
    /// plays on where it stopped. The item that failed never plays again by itself.
    func retryPlayback() {
        guard let audiobook = currentAudiobook, !isLoading else { return }
        teardownPlayer()
        loadAudiobook(audiobook)
        pendingAutoplay = true
    }

    /// Drops everything pointing at the book — used when it is deleted from the library.
    func unload() {
        RecapPlayer.shared.end()
        logListening()
        PlaybackCheckpoint.clear()
        unsavedPosition = nil
        loadTask?.cancel()
        stopProgressPersistence()
        cancelSleepTimer()
        clearUndoSeek()
        teardownPlayer()
        currentAudiobook = nil
        pendingAutoplay = false
        pendingSeek = nil
        isLoading = false
        isReady = false
        playbackState = .stopped
        clearNowPlayingInfo()
        publishPlaybackSnapshot(reloadTimeline: true)
    }

    /// Opens the current book again where it is, playing on if it was: its audio moved, as when
    /// a streamed book finishes downloading.
    func reloadCurrentBook() {
        guard let audiobook = currentAudiobook, player != nil, !isLoading else { return }
        let wasPlaying = isPlaying()
        persistProgress()
        teardownPlayer()
        // Paused, it leaves other apps' audio alone until the listener plays it.
        loadAudiobook(audiobook, activatesSession: wasPlaying)
        if wasPlaying { startPlaybackAfterOpeningBook() }
    }

    private func teardownPlayer() {
        guard let player else { return }
        player.tearDown()
        self.player = nil
    }
}
