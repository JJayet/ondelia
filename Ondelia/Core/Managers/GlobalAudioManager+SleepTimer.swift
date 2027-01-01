import Foundation

extension GlobalAudioManager {
    /// UserDefaults keys. The toggle is bound from Settings; the other two remember the last
    /// timer chosen so the automatic one repeats it.
    static let autoSleepTimerKey = "playback.autoSleepTimer"
    static let lastSleepTimerSecondsKey = "sleepTimer.lastSeconds"
    static let lastSleepTimerEndOfChapterKey = "sleepTimer.lastEndOfChapter"

    func setSleepTimer(_ seconds: TimeInterval) {
        UserDefaults.standard.set(seconds, forKey: Self.lastSleepTimerSecondsKey)
        UserDefaults.standard.set(false, forKey: Self.lastSleepTimerEndOfChapterKey)
        startSleepTimer(seconds)
    }

    /// Starts the remembered timer when the setting is on and none is running. Called on every
    /// play, so a timer that already fired is set again on the next resume.
    func startAutomaticSleepTimerIfEnabled() {
        // Playing again: no longer waiting for a shake after a timer.
        if sleepTimer == nil { sleepShake.stop() }
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: Self.autoSleepTimerKey), sleepTimer == nil else { return }
        if defaults.bool(forKey: Self.lastSleepTimerEndOfChapterKey) {
            setSleepTimerEndOfChapter()
            return
        }
        setSleepTimer(Self.lastSleepTimerSeconds)
    }

    /// The last length chosen, 15 minutes before there is one.
    static var lastSleepTimerSeconds: TimeInterval {
        UserDefaults.standard.object(forKey: lastSleepTimerSecondsKey) as? TimeInterval ?? 900
    }

    private func startSleepTimer(_ seconds: TimeInterval) {
        cancelSleepTimer()
        sleepTimeRemaining = seconds
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // An end-of-chapter timer follows the book, not the clock: a speed change or a
                // seek changes how long the rest of the chapter takes.
                if let end = self.sleepChapterEnd {
                    self.sleepTimeRemaining = self.sleepSecondsUntil(end)
                } else {
                    self.sleepTimeRemaining -= 1
                }
                // Fade over the last 10 seconds: waking up to a mid-sentence cut is worse
                // than losing the last few words to a fade.
                // Every tick, so a skip back out of the fade brings the volume back up.
                let fade = min(1, max(self.sleepTimeRemaining, 0) / Self.sleepFadeDuration)
                self.player?.fade(to: Float(fade))
                guard self.sleepTimeRemaining <= 0 else {
                    if self.sleepTimeRemaining <= SleepShakeMonitor.leadTime {
                        self.sleepShake.start { GlobalAudioManager.shared.restartSleepTimer() }
                    }
                    return
                }
                self.sleepTimerRanOut()
            }
        }
    }

    func sleepTimerRanOut() {
        let stopsAtChapterEnd = sleepChapterEnd != nil
        let audiobookID = currentAudiobook?.id
        // Whatever is heard: a summary or a passage would go on with the audiobook after it.
        remotePause()
        cancelSleepTimer()
        sleepShake.startAfterStop {
            GlobalAudioManager.shared.resumeAfterSleep(audiobookID, untilChapterEnd: stopsAtChapterEnd)
        }
    }

    /// Stops at the end of the chapter containing the current position. No chapters: 15 minutes.
    ///
    /// The chapter's end is a position in the book, not a number of seconds on a clock: at 2x it
    /// arrives in half the time, and a seek or a speed change moves it again. So the boundary is
    /// remembered and the countdown recomputed from it on every tick.
    func setSleepTimerEndOfChapter() {
        UserDefaults.standard.set(true, forKey: Self.lastSleepTimerEndOfChapterKey)
        let now = getCurrentTime()
        guard let chapter = currentAudiobook?.sortedChapters.current(at: now), now < chapter.endTime else {
            startSleepTimer(900)
            return
        }
        startSleepTimer(sleepSecondsUntil(chapter.endTime))
        sleepChapterEnd = chapter.endTime
    }

    // MARK: - More of a running timer

    func extendSleepTimer(by seconds: TimeInterval) {
        guard sleepTimer != nil, sleepChapterEnd == nil else { return }
        sleepTimeRemaining += seconds
        sleepTimerExtended()
    }

    /// The end of the chapter after the one a running timer stops at.
    var chapterEndAfterSleep: TimeInterval? {
        guard let end = sleepChapterEnd else { return nil }
        // A second's room: chapters do not always meet to the millisecond.
        return currentAudiobook?.sortedChapters.first { $0.endTime > end + 1 }?.endTime
    }

    func extendSleepTimerByChapter() {
        guard sleepTimer != nil, let end = chapterEndAfterSleep else { return }
        sleepChapterEnd = end
        sleepTimeRemaining = sleepSecondsUntil(end)
        sleepTimerExtended()
    }

    /// Out of the fade at once rather than on the next tick.
    private func sleepTimerExtended() {
        sleepShake.stop()
        player?.fade(to: 1)
    }

    /// Shaken while running out: the same timer again, or one more chapter.
    func restartSleepTimer() {
        guard sleepTimer != nil else { return }
        if sleepChapterEnd == nil {
            setSleepTimer(Self.lastSleepTimerSeconds)
        } else {
            extendSleepTimerByChapter()
        }
    }

    /// Shaken just after it stopped playback: the same timer again, and on with the audiobook.
    private func resumeAfterSleep(_ audiobookID: UUID?, untilChapterEnd: Bool) {
        guard let audiobookID, currentAudiobook?.id == audiobookID, !isPlaying() else { return }
        untilChapterEnd ? setSleepTimerEndOfChapter() : setSleepTimer(Self.lastSleepTimerSeconds)
        resumePlayback()
    }

    /// Wall-clock seconds until a position in the book, at the speed playing now.
    func sleepSecondsUntil(_ position: TimeInterval) -> TimeInterval {
        let rate = Double(getPlaybackRate())
        let remaining = max(position - getCurrentTime(), 0)
        return rate > 0 ? remaining / rate : remaining
    }

    static let sleepFadeDuration: TimeInterval = 10

    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepShake.stop()
        sleepTimeRemaining = 0
        sleepChapterEnd = nil
        // Whatever the fade left behind, the next play starts at full volume.
        player?.fade(to: 1)
    }
}
