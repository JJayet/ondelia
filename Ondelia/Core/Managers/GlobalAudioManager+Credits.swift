import Foundation

/// Credits an automatic skip just passed, kept while the undo for it is on offer.
struct SkippedCredits: Equatable {
    /// Where playback was when it skipped: the undo's target.
    let origin: TimeInterval
    /// The first being the credits playback ran into.
    let spans: [CreditsSpan]

    var kind: CreditsSpan.Kind { spans.first?.kind ?? .opening }
}

// MARK: - Opening and closing credits
//
// Playback that runs into credits steps over them, when the listener asked for that. Credits
// the listener went to on purpose play: a chapter tapped in the list, a scrub, an undo.
extension GlobalAudioManager {
    /// The loaded audiobook's credits, in start order. Empty when credits are left alone.
    private var creditsSpans: [CreditsSpan] {
        guard let audiobook = currentAudiobook else { return [] }
        return CreditsStore.shared.spans(for: audiobook.id)
    }

    /// Called on every playback tick. See `CreditsSkip.decision` for the rules.
    func skipCreditsIfEntered(from previous: TimeInterval, to current: TimeInterval) {
        guard playbackState == .playing, CreditsSkipMode.current == .automatic else { return }
        let spans = creditsSpans
        guard !spans.isEmpty else { return }
        // Held credits are let go once playback has left them, so the next pass skips again.
        if !heldCredits.isEmpty {
            heldCredits = heldCredits.filter { id in spans.contains { $0.id == id && $0.contains(current) } }
        }
        // An end-of-chapter sleep timer stops here; skipping would carry on into the next chapter.
        if let sleepChapterEnd, abs(sleepChapterEnd - current) <= CreditsSkip.largestTick { return }

        guard case .skip(let target, let passed) = CreditsSkip.decision(
            from: previous, to: current, spans: spans, held: heldCredits, duration: getDuration()
        ) else { return }
        skip(to: target, over: passed, from: current)
    }

    /// The credits under the playhead, for the player's Skip button. Nil when credits are left
    /// alone, or when there are none here.
    var creditsAtPlayhead: CreditsSpan? {
        guard CreditsSkipMode.current != .off else { return nil }
        return creditsSpans.span(at: getCurrentTime())
    }

    /// The Skip button: past the credits under the playhead, and any that follow at once.
    func skipCreditsAtPlayhead() {
        let spans = creditsSpans
        let now = getCurrentTime()
        guard let span = spans.span(at: now) else { return }
        let run = spans.run(from: span)
        let duration = getDuration()
        let target = duration > 0 ? min(run.end, duration - CreditsSkip.endMargin) : run.end
        skip(to: target, over: run.spans, from: now)
    }

    /// A scan just saved credits for `audiobookID`. If playback ran into them a moment before
    /// they were known, it steps over them now, as it would have.
    func creditsDetected(in audiobookID: UUID) {
        guard currentAudiobook?.id == audiobookID, playbackState == .playing,
              CreditsSkipMode.current == .automatic else { return }
        let now = getCurrentTime()
        guard let span = creditsSpans.span(at: now), !heldCredits.contains(span.id),
              now - span.start <= CreditsSkip.lateEntry else { return }
        skipCreditsAtPlayhead()
    }

    private func skip(to target: TimeInterval, over spans: [CreditsSpan], from origin: TimeInterval) {
        guard target > origin else { return }
        heldCredits.subtract(spans.map(\.id))
        rememberSeekOrigin(origin, target: target)
        // Only when the jump was long enough to be offered back.
        skippedCredits = undoSeekOrigin == origin ? SkippedCredits(origin: origin, spans: spans) : nil
        performSeek(to: target)
    }

    /// A seek the listener made into credits: they play, this once.
    func holdCredits(at time: TimeInterval) {
        guard let span = creditsSpans.span(at: time) else { return }
        heldCredits.insert(span.id)
    }

    /// Whether the chapter skips step over `chapter`: it is nothing but credits, and credits
    /// are skipped automatically.
    func isSkippedCredits(_ chapter: ChapterModel) -> Bool {
        guard CreditsSkipMode.current == .automatic, chapter.endTime > chapter.startTime else { return false }
        return creditsSpans.covering(chapter.startTime..<chapter.endTime) != nil
    }

    /// The furthest back a rewind from `time` may go without re-entering credits it is past.
    func creditsFloor(before time: TimeInterval) -> TimeInterval {
        guard CreditsSkipMode.current == .automatic else { return 0 }
        return creditsSpans.last { $0.end <= time }?.end ?? 0
    }
}
