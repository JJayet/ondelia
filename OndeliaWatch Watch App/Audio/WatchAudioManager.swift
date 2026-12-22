import AVFoundation
import Foundation
import SwiftData

enum WatchPlaybackState: Equatable {
    case idle
    case playing
    case paused
}

/// The watch's playback. Deliberately thin: one `AudiobookPlayer`, the progress writes the sync
/// rules need, and the timer/speed/bookmark bits the player screen offers. The iPhone's
/// `GlobalAudioManager` is not mirrored here — none of what it coordinates exists on the watch.
@MainActor
@Observable
final class WatchAudioManager {
    static let shared = WatchAudioManager()

    let player = AudiobookPlayer()

    private(set) var currentBook: AudiobookModel?
    /// The player holds `currentBook` at the listener's position. False while it loads, which
    /// over the network takes seconds: until then the player stands at 0:00, and that must reach
    /// neither the book nor the phone.
    private(set) var isReady = false
    /// Where the listener is in `currentBook`: the player's clock once it is loaded, the saved
    /// position until then.
    var position: TimeInterval { isReady ? player.currentTime : currentBook?.currentPosition ?? 0 }
    /// The load in flight, so a tap on Play during it waits for it.
    private var loading: Task<Void, Never>?
    /// True once activating the audio session failed, which on this platform means "no
    /// Bluetooth route": the view turns it into "Connect AirPods".
    private(set) var needsHeadphones = false
    /// Set when playback stopped at a chapter this watch has not been sent yet.
    private(set) var waitingForChapter: Int?
    /// The book plays from the server rather than from chapter files on the watch.
    private(set) var isStreaming = false

    var sleepTimer: SleepTimerOption = .off
    private(set) var sleepTimeRemaining: TimeInterval?

    /// The speeds the picker offers, and the only ones ever stored.
    static let speeds: [Float] = [0.8, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0]

    var playbackState: WatchPlaybackState {
        guard currentBook != nil else { return .idle }
        return player.isPlaying ? .playing : .paused
    }

    // Ticker bookkeeping, driven from `WatchAudioManager+Progress`.
    var ticker: Task<Void, Never>?
    var secondsSincePersist = 0
    /// Real seconds played since the phone was last told, for its listening log.
    var listenedSecondsUnsent = 0
    var lastChapterNumber: Int?
    var remoteCommandsInstalled = false
    @ObservationIgnored var sessionObservers: [any NSObjectProtocol] = []
    /// Playback stopped for a call or an alarm, not by the listener.
    var wasInterrupted = false

    private init() {}

    // MARK: - Loading

    /// Makes `book` current and gets its audio ready. Asked again for the same book while that
    /// runs, it waits for it; asked for another, that one wins.
    func load(_ book: AudiobookModel) async {
        // Current, but neither ready nor loading: its playback failed.
        guard currentBook?.id != book.id || (!isReady && loading == nil) else {
            await loading?.value
            return
        }
        persistProgress()
        isReady = false
        stopTicker()
        // The previous book's tracks go before the switch: a failed load would otherwise play
        // them under this book and write their position into it.
        player.tearDown()
        currentBook = book
        waitingForChapter = nil
        lastChapterNumber = nil
        installCallbacks()
        // Cancelled rather than waited for: each step checks before touching the player.
        loading?.cancel()
        let task = Task { await prepare(book) }
        loading = task
        await task.value
        if loading == task { loading = nil }
    }

    private func prepare(_ book: AudiobookModel) async {
        let isLoaded = await loadTracks(for: book)
        guard !Task.isCancelled else { return }
        guard isLoaded else {
            Log.audio.error("❌ WatchAudioManager: nothing playable for this book")
            // Not current, so asking for it again tries again.
            currentBook = nil
            updateNowPlaying()
            return
        }
        player.setPlaybackRate(book.speed)
        player.seek(to: book.currentPosition)
        isReady = true
        book.lastPlayed = Date()
        updateNowPlaying()
    }

    /// Loads if needed, then plays.
    func loadAndPlay(_ book: AudiobookModel) async {
        await load(book)
        // Another book was opened meanwhile.
        guard currentBook?.id == book.id else { return }
        await startPlayback()
    }

    /// The chapter files when the one at the position is here, the server when it is not and
    /// the book is linked, and the files again, as before streaming, when neither works.
    private func loadTracks(for book: AudiobookModel) async -> Bool {
        isStreaming = false
        let onDisk = PhoneSyncService.shared.chaptersOnDisk(bookID: book.id)
        let isHere = book.currentChapterNumber.map(onDisk.contains) ?? false
        if !isHere, let tracks = await WatchServerAccount.shared.streamTracks(for: book) {
            guard !Task.isCancelled else { return false }
            if player.load(tracks: tracks) {
                isStreaming = true
                return true
            }
        }
        guard !Task.isCancelled else { return false }
        return await player.load(book)
    }

    /// Carries on from `position` over the network: the next chapter is not on the watch.
    /// False when the server cannot be reached, which leaves waiting for the phone.
    func continueStreaming(_ book: AudiobookModel, from position: TimeInterval) async -> Bool {
        guard currentBook?.id == book.id, let tracks = await WatchServerAccount.shared.streamTracks(for: book) else {
            return false
        }
        // Another book was opened meanwhile: the player is no longer this one's to load, and
        // there is nothing to wait for either.
        guard currentBook?.id == book.id, isReady else { return true }
        guard player.load(tracks: tracks) else { return false }
        isStreaming = true
        player.setPlaybackRate(book.speed)
        player.seek(to: position)
        await startPlayback()
        return true
    }

    private func installCallbacks() {
        player.onTrackEnded = { [weak self] index in self?.handleTrackEnded(index) }
        player.onPlaybackEnded = { [weak self] in self?.handlePlaybackEnded() }
        player.onPlaybackFailed = { [weak self] in self?.handlePlaybackFailed() }
    }

    // MARK: - Transport

    func play() {
        Task {
            if let currentBook, !isReady {
                await loadAndPlay(currentBook)
            } else {
                await startPlayback()
            }
        }
    }

    func startPlayback() async {
        guard isReady, let book = currentBook else { return }
        let wasPlaying = player.isPlaying
        guard await activateAudioSession(), isReady, currentBook?.id == book.id else { return }
        // Whichever side starts, the other one stops: the pause produces a progress write that
        // lands before this side's first tick. Only on the edge — a chapter jump made while
        // already playing comes through here too and has nothing to announce.
        if !wasPlaying {
            PhoneSyncService.shared.send(SyncEvent.pauseOtherSide, urgent: true)
        }
        waitingForChapter = nil
        wasInterrupted = false
        player.play()
        startTicker()
        updateNowPlaying()
    }

    func pause() {
        // During a call, a pause means not to start again after it.
        wasInterrupted = false
        guard player.isPlaying else { return }
        player.pause()
        persistProgress()
        updateNowPlaying()
    }

    func toggle() {
        if player.isPlaying { pause() } else { play() }
    }

    func skipForward() {
        seek(to: player.currentTime + PhoneSyncService.shared.skipForwardSeconds)
    }

    func skipBackward() {
        seek(to: player.currentTime - PhoneSyncService.shared.skipBackSeconds)
    }

    func seek(to time: TimeInterval, persist: Bool = true) {
        guard isReady else { return }
        player.seek(to: time)
        if persist { persistProgress() }
        updateNowPlaying()
    }

    func playChapter(number: Int) {
        guard isReady, let book = currentBook,
              let chapter = book.sortedChapters.first(where: { Int($0.chapterNumber) == number }) else { return }
        seek(to: chapter.startTime)
        play()
    }

    /// The book need not be the one loaded here: it can be playing on the phone, which applies
    /// the speed when it hears of it.
    func setRate(_ rate: Float, for book: AudiobookModel) {
        book.speed = rate
        WatchLibraryStore.save()
        let sync = PhoneSyncService.shared
        sync.pendingSpeeds[book.id] = PendingSpeed(speed: Double(rate), chosenAt: Date())
        sync.send(SyncEvent.speedChanged(bookID: book.id, speed: Double(rate)))
        guard currentBook?.id == book.id else { return }
        player.setPlaybackRate(rate)
        updateNowPlaying()
    }

    func stop() {
        persistProgress()
        stopTicker()
        loading?.cancel()
        loading = nil
        isReady = false
        player.tearDown()
        currentBook = nil
        isStreaming = false
        waitingForChapter = nil
        sleepTimer = .off
        sleepTimeRemaining = nil
        updateNowPlaying()
    }

    func unloadIfPlaying(bookID: UUID) {
        guard currentBook?.id == bookID else { return }
        stop()
    }

    private func handlePlaybackEnded() {
        stopTicker()
        persistProgress()
        updateNowPlaying()
    }

    /// A file that cannot be read or a stream that broke off. What failed never plays again, so
    /// its tracks go: the next Play opens the book anew, where the listener was.
    private func handlePlaybackFailed() {
        stopTicker()
        persistProgress()
        isReady = false
        player.tearDown()
        updateNowPlaying()
    }

    // MARK: - Internal setters used by the extensions

    func setWaitingForChapter(_ number: Int?) {
        waitingForChapter = number
    }

    func setNeedsHeadphones(_ value: Bool) {
        needsHeadphones = value
    }

    func setSleepTimeRemaining(_ value: TimeInterval?) {
        sleepTimeRemaining = value
    }
}
