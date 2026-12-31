import Foundation
import LibraryModels

extension GlobalAudioManager {
    /// Whether the player still stands where the book opened, give or take a few seconds of
    /// playing, with the server's answer yet to come. That answer then moves it even while it
    /// plays; once the listener has gone elsewhere, it does not.
    var awaitsServerPosition: Bool {
        guard let openedBeforePull, let player else { return false }
        return abs(player.currentTime - openedBeforePull) < AudiobookShelfService.pullGrace
    }

    /// How often a playing book notes where it is on this device (see `PlaybackCheckpoint`), and
    /// refreshes the widget data and the lock screen.
    private static let progressTickInterval: TimeInterval = 5
    /// How long a playing book nobody touches goes without writing its position to the library.
    /// Every write is also an iCloud upload, which wakes the radio, so they follow what the
    /// listener does: play, pause, seek, skip. This bounds how far behind other devices can be.
    private static let progressSaveInterval: TimeInterval = 10 * 60
    /// The same for what happens often, or by itself: a new chapter, the app left or opened.
    private static let eventSaveInterval: TimeInterval = 60

    /// Pure: whether a playing book's position is due for another write to the library. Half a
    /// tick early counts: ticks land a few milliseconds off, and one just short of the interval
    /// would put the write off by a whole tick.
    static func isProgressSaveDue(lastSave: Date, atEvent: Bool = false, now: Date = Date()) -> Bool {
        let interval = atEvent ? eventSaveInterval : progressSaveInterval
        return now.timeIntervalSince(lastSave) >= interval - progressTickInterval / 2
    }

    /// Starts writing the playback position to the library while a book plays.
    ///
    /// Owned here rather than in `PlayerViewModel`, because playback outlives the player screen:
    /// the mini player, the lock screen and App Shortcuts all play with no view ticking.
    /// Driven from the manager, a kill or a crash costs at most `progressTickInterval` seconds
    /// instead of everything since the app was last backgrounded.
    func startProgressPersistence() {
        guard progressTimer == nil else { return }
        // The first tick writes: the book goes to the top of Continue Reading, here and elsewhere.
        lastProgressSave = .distantPast
        progressTimer = Timer.scheduledTimer(
            withTimeInterval: Self.progressTickInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.progressTick() }
        }
    }

    /// One tick of the timer: writes the position to the library when that is due and to this
    /// device in between, and refreshes the widget data and the lock screen every time.
    func progressTick(now: Date = Date()) {
        // The tick a pause overtook has nothing left to write.
        if playbackState == .playing, let book = currentAudiobook {
            let position = getCurrentTime()
            let chapter = book.sortedChapters.currentIndex(at: position)
            let entersChapter = chapter != savedChapter
            let leavesChapter = chapter != reachedChapter
            reachedChapter = chapter
            // Playing into the last seconds is a Finish, which the library has to hear about.
            let finishes = hasPlayedToPosition && !book.isFinished && ListenerState.isAtEnd(position, of: book)
            if finishes || Self.isProgressSaveDue(lastSave: lastProgressSave, atEvent: entersChapter, now: now) {
                persistProgress(now: now)
            } else {
                writeCheckpoint(of: book, at: position, now: now)
                // The next write to the library can be ten minutes away. Throttles itself.
                AudiobookShelfService.shared.pushProgress(for: book, at: position)
            }
            // Played through, not jumped out of: there is a note to write on the one behind. Told once, while the
            // write above can wait for several ticks.
            if leavesChapter, hasPlayedToPosition { ChapterNotes.shared.chapterEnded(in: book) }
            if hasPlayedToPosition { ChapterNotes.shared.played(book, to: position) }
            WatchSyncService.shared.phoneIsPlaying(book, at: position)
            AudiobookShelfService.shared.downloadNextIfDue(after: book, at: position)
        }
        // Refreshes the widget data even with the player screen closed.
        // No timeline reload: the widget interpolates from `updatedAt` and the rate, and
        // reloading every few seconds burns the widget's refresh budget for nothing.
        publishPlaybackSnapshot()
        // The lock screen only extrapolates within one chapter; this moves it to the next.
        updateNowPlayingInfo()
    }

    private func writeCheckpoint(of book: AudiobookModel, at position: TimeInterval, now: Date) {
        unsavedPosition = position
        PlaybackCheckpoint(
            audiobookID: book.id,
            position: position,
            hasPlayedToPosition: hasPlayedToPosition,
            listening: unloggedListening,
            listenedFrom: unloggedStretch?.start,
            listenedTo: unloggedStretch?.end,
            date: now
        ).write()
    }

    /// Hands the library what the last launch did not get to save. Once per launch: from then on
    /// the file is this launch's own, and what it holds is still counted here too.
    func restoreCheckpoint() {
        guard !hasRestoredCheckpoint, ListenerState.shared.store.isLoaded else { return }
        hasRestoredCheckpoint = true
        ListenerState.shared.restoreCheckpoint()
    }

    /// Counts what was heard between two ticks. Measured by how far playback got, not by the
    /// clock: a stalled stream moves nowhere, and a seek is not listening.
    func countListening(from previous: TimeInterval, to current: TimeInterval) {
        let listened = Self.listened(from: previous, to: current, rate: Double(getPlaybackRate()))
        guard listened > 0 else { return }
        // A seek made while paused reports a tick too, and it can land a hair past its target.
        if playbackState == .playing { hasPlayedToPosition = true }
        unloggedListening += listened
        unloggedStretch = (unloggedStretch?.start ?? previous, current)
    }

    /// Plays pauses in the narration faster, when the listener asked for that.
    func shortenPauses() {
        guard let player, playbackState == .playing else { return }
        // `countListening` counts at the listener's speed, so what a pause cost less comes off.
        pauseSkipper.tick(player, at: player.currentTime, stops: timedStops) { [weak self] saved in
            guard let self else { return }
            self.unloggedListening = max(self.unloggedListening - saved, 0)
        }
    }

    /// Pure: the wall-clock seconds spent hearing the audiobook from `previous` to `current`.
    static func listened(from previous: TimeInterval, to current: TimeInterval, rate: Double) -> TimeInterval {
        let step = current - previous
        guard rate > 0, step > 0, step <= CreditsSkip.largestTick else { return 0 }
        return step / rate
    }

    /// Hands the listening log what was heard since the last time. Lives here, next to progress,
    /// for the same reason: it runs whenever a book plays, player screen open or not.
    func logListening(into statistics: ReadingStatistics = .shared) {
        guard unloggedListening > 0 else { return }
        defer {
            unloggedListening = 0
            unloggedStretch = nil
        }
        guard let audiobook = currentAudiobook else { return }
        statistics.addListeningTime(unloggedListening, for: audiobook, over: unloggedStretch)
    }

    func stopProgressPersistence() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    /// Writes the current position. `isReady && !isLoading` already excludes what a zero check
    /// was guarding — a book still loading reads back as time zero until its seek lands — so a
    /// zero reaching here means the listener seeked to the start, and has to be persisted.
    /// A position playback was moved to, and has not played on from, is never a Finish: see
    /// `ListenerState.Change.seek`.
    func persistProgress(now: Date = Date()) {
        guard let audiobook = currentAudiobook, isReady, !isLoading else { return }
        // Playback can start before the store finishes loading (an App Shortcut on a cold launch).
        guard AudiobookManager.shared.swiftDataController.isLoaded else { return }
        // The log first, so one save carries both: left dirty, the store saves itself again.
        logListening()
        let time = getCurrentTime()
        lastProgressSave = now
        savedChapter = audiobook.sortedChapters.currentIndex(at: time)
        reachedChapter = savedChapter
        ListenerState.shared.apply(hasPlayedToPosition ? .position(time) : .seek(time), to: audiobook, from: .player)
        PlaybackCheckpoint.clear()
        unsavedPosition = nil
    }

    /// The listener left the app, or came back to it. Paused, the pause wrote the position already.
    func persistProgressIfPlaying(now: Date = Date()) {
        guard playbackState == .playing,
              Self.isProgressSaveDue(lastSave: lastProgressSave, atEvent: true, now: now) else { return }
        persistProgress(now: now)
    }

    /// One place for "playback state changed": persist, keep the timer honest, and refresh the
    /// widgets, whether or not the player screen is open.
    func playbackStateDidChange() {
        if playbackState == .playing {
            startProgressPersistence()
        } else {
            stopProgressPersistence()
            persistProgress()
        }
        // Position and rate, so the lock screen and Control Center extrapolate from the right
        // point instead of the one the book was loaded at.
        updateNowPlayingInfo()
        // A state change is worth a real timeline reload; the periodic tick above is not.
        publishPlaybackSnapshot(reloadTimeline: true)
        WatchSyncService.shared.phonePlaybackStateDidChange()
    }
}
