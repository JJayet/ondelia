import Foundation

extension GlobalAudioManager {
    /// How often a playing book refreshes the widget data and the lock screen.
    private static let progressTickInterval: TimeInterval = 5
    /// How often a playing book writes its position to the library. Every write is also an iCloud
    /// upload, which keeps the radio awake: every five seconds drained the battery.
    private static let progressSaveInterval: TimeInterval = 30

    /// Pure: whether a playing book's position is due for another write. Half a tick early counts:
    /// ticks land a few milliseconds off, and one just short of the interval would put the write
    /// off by a whole tick.
    static func isProgressSaveDue(lastSave: Date, now: Date = Date()) -> Bool {
        now.timeIntervalSince(lastSave) >= progressSaveInterval - progressTickInterval / 2
    }

    /// Starts writing the playback position to the library while a book plays.
    ///
    /// Owned here rather than in `PlayerViewModel`, because playback outlives the player screen:
    /// the mini player, the lock screen and App Shortcuts all play with no view ticking.
    /// Driven from the manager, a kill or a crash costs at most `progressSaveInterval` seconds
    /// instead of everything since the app was last backgrounded.
    func startProgressPersistence() {
        guard progressTimer == nil else { return }
        lastProgressSave = .distantPast
        progressTimer = Timer.scheduledTimer(
            withTimeInterval: Self.progressTickInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.progressTick() }
        }
    }

    /// One tick of the timer: writes the position when that is due, and refreshes the widget data
    /// and the lock screen every time.
    func progressTick(now: Date = Date()) {
        if Self.isProgressSaveDue(lastSave: lastProgressSave, now: now) {
            lastProgressSave = now
            // The log first, so one save carries both: left dirty, the store saves itself again.
            logListening()
            persistProgress()
            if let book = currentAudiobook { AudiobookShelfService.shared.downloadNextIfDue(after: book) }
        }
        // Refreshes the widget data even with the player screen closed.
        // No timeline reload: the widget interpolates from `updatedAt` and the rate, and
        // reloading every few seconds burns the widget's refresh budget for nothing.
        publishPlaybackSnapshot()
        // The lock screen only extrapolates within one chapter; this moves it to the next.
        updateNowPlayingInfo()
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
    func persistProgress() {
        guard let audiobook = currentAudiobook, isReady, !isLoading else { return }
        // Playback can start before the store finishes loading (an App Shortcut on a cold launch).
        guard AudiobookManager.shared.swiftDataController.isLoaded else { return }
        let time = getCurrentTime()
        ListenerState.shared.apply(hasPlayedToPosition ? .position(time) : .seek(time), to: audiobook, from: .player)
    }

    /// One place for "playback state changed": persist, keep the timer honest, and refresh the
    /// widgets, whether or not the player screen is open.
    func playbackStateDidChange() {
        if playbackState == .playing {
            startProgressPersistence()
        } else {
            stopProgressPersistence()
            logListening()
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
