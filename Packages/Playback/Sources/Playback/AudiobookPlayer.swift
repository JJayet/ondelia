import AVFoundation
import Foundation
import Observation
import os

let logger = Logger(subsystem: "io.jayet.Isora", category: "audio")

/// One audio file placed on the book's timeline.
///
/// A single-file book has exactly one of these, so the rest of the player never needs to know
/// which kind of book it is holding.
public struct AudiobookTrack: Sendable, Equatable {
    public let url: URL
    /// Offset of this file from the start of the book.
    public let start: TimeInterval
    public let duration: TimeInterval
    /// Sent with every request for a streamed track (the server's bearer token); empty for a
    /// file on the device.
    public var httpHeaders: [String: String] = [:]

    public var end: TimeInterval { start + duration }

    public init(url: URL, start: TimeInterval, duration: TimeInterval, httpHeaders: [String: String] = [:]) {
        self.url = url
        self.start = start
        self.duration = duration
        self.httpHeaders = httpHeaders
    }
}

/// Plays an audiobook, whether it is one file or a folder of chapter files.
///
/// Built on `AVQueuePlayer`, which already does what the two previous engines did by hand: it
/// preloads the next item, advances at the end of one, and keeps only a small window buffered.
/// All this type adds is the timeline — mapping between a position in the book and a position
/// inside whichever file is playing.
///
/// Everything runs on the main actor. The old engines drove `AVPlayer` from private dispatch
/// queues and wrote player state from several of them at once, which is what made their state
/// races possible. The audio session and the remote controls are process-wide rather than
/// per-book, so they live on each app's audio manager instead of here.
@MainActor
@Observable
public final class AudiobookPlayer {
    /// Exposed so the manager and tests can inspect the underlying player.
    public let player = AVQueuePlayer()

    /// Whether playback is wanted: what the play button shows, and what `isBuffering` holds up.
    public private(set) var isPlaying = false
    /// Playing, but silent: AVFoundation is waiting for data. Only after half a second of it,
    /// as every play and seek waits for a moment.
    public private(set) var isBuffering = false
    /// Position in the book, not in the current file.
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    /// The listener's speed. A pause in the narration may play faster: see `hurry(at:)`.
    public private(set) var playbackRate: Float = 1
    private var isHurrying = false
    public private(set) var currentChapterIndex = 0
    public private(set) var tracks: [AudiobookTrack] = []

    /// Called when the queue runs out, so the manager can settle its own state.
    public var onPlaybackEnded: (@MainActor () -> Void)?
    /// Called when AVFoundation rejects the item that was supposed to play. A file can pass
    /// loading — the manifest carries its duration — and only fail once it is decoded.
    public var onPlaybackFailed: (@MainActor () -> Void)?
    /// Called when `isBuffering` changes.
    public var onBufferingChanged: (@MainActor () -> Void)?
    /// Called with the track that just finished, before the queue moves on to the next one.
    /// The watch uses it to stop at a chapter it has not been sent yet.
    public var onTrackEnded: (@MainActor (_ trackIndex: Int) -> Void)?
    /// Called on every playback tick with the position before it and the one it reached, so
    /// the manager can tell playback running into something from a seek landing on it.
    public var onTick: (@MainActor (_ previous: TimeInterval, _ current: TimeInterval) -> Void)?

    /// Maps a queued item back to its track, so a tick can tell where playback has reached.
    private var trackIndexByItem: [ObjectIdentifier: Int] = [:]
    private var timeObserver: Any?
    private var itemObservers: [any NSObjectProtocol] = []
    private var statusObservers: [NSKeyValueObservation] = []
    private var bufferingTask: Task<Void, Never>?
    /// Counts what replaced the timeline, so a load that took a while can tell it came too late.
    private var timelineGeneration = 0
    /// The seek AVFoundation is still carrying out. Until it lands the item reports, and plays,
    /// where it was.
    private var seekInFlight: SeekInFlight?
    private struct SeekInFlight {
        let id = UUID()
        let target: TimeInterval
        let started = ContinuousClock.now
    }
    /// How far from its end a queue may run empty and still have played the book through: a
    /// server's idea of a file's length is not exact.
    private static let endSlack: TimeInterval = 10
    /// How long a seek may take before the player's own clock is believed again.
    private static let longestSeek: Duration = .seconds(3)

    public init() {
        player.actionAtItemEnd = .advance
        #if !os(watchOS)
        player.allowsExternalPlayback = false
        #endif
    }

    /// Stops playback and releases the queue. The manager calls this before dropping the player
    /// rather than relying on `deinit` running at a useful moment — which is what the old
    /// engines did, leaving remote-control targets registered against dead objects.
    public func tearDown() {
        pause()
        removeObservers()
        player.removeAllItems()
        trackIndexByItem.removeAll()
        tracks = []
        currentTime = 0
        duration = 0
        currentChapterIndex = 0
        timelineGeneration += 1
        settleSeek()
    }

    // MARK: - Loading

    /// Reads the book's layout off the main actor, then queues it.
    /// Returns false when the book has no playable audio, or when something else was loaded, or
    /// the player torn down, while the layout was being read.
    @discardableResult
    public func load(at url: URL, fallbackDuration: TimeInterval) async -> Bool {
        let generation = timelineGeneration
        let newTracks = await Self.makeTracks(at: url, fallbackDuration: fallbackDuration)
        guard generation == timelineGeneration else { return false }
        guard !newTracks.isEmpty else {
            logger.error("❌ AudiobookPlayer: No playable audio at \(url.lastPathComponent)")
            return false
        }
        return load(tracks: newTracks)
    }

    /// Queues a timeline worked out elsewhere — a streamed book's, from its server.
    @discardableResult
    public func load(tracks newTracks: [AudiobookTrack]) -> Bool {
        guard !newTracks.isEmpty else { return false }
        timelineGeneration += 1
        settleSeek()
        tracks = newTracks
        // A stored total can disagree with the files on disk; the timeline we actually play wins.
        duration = newTracks.last?.end ?? 0
        currentTime = 0
        moveQueue(to: 0)
        addObservers()
        logger.debug("✅ AudiobookPlayer: Loaded \(newTracks.count) track(s)")
        return true
    }

    /// Rebuilds the queue so `index` plays next. `AVQueuePlayer` only ever moves forwards, so
    /// reaching an earlier chapter means handing it a fresh queue.
    ///
    /// ponytail: queues every remaining track at once. AVQueuePlayer buffers only the head, so
    /// this stays cheap for a few hundred chapters; window it if profiling ever says otherwise.
    private func moveQueue(to index: Int) {
        player.removeAllItems()
        trackIndexByItem.removeAll()
        guard tracks.indices.contains(index) else { return }
        for offset in index..<tracks.count {
            let track = tracks[offset]
            // The header key is not in the public headers, and it is how every streaming
            // client passes auth to AVFoundation; a token in the URL would reach server logs.
            let asset = track.httpHeaders.isEmpty
                ? AVURLAsset(url: track.url)
                : AVURLAsset(url: track.url, options: ["AVURLAssetHTTPHeaderFieldsKey": track.httpHeaders])
            let item = AVPlayerItem(asset: asset)
            #if !os(watchOS)
            // Default is mono and stereo only: a Dolby Atmos track would play, but unspatialised.
            item.allowedAudioSpatializationFormats = .monoStereoAndMultichannel
            #endif
            trackIndexByItem[ObjectIdentifier(item)] = offset
            player.insert(item, after: nil)
        }
        currentChapterIndex = index
    }

    // MARK: - Transport

    public func play() {
        guard !tracks.isEmpty else { return }
        // `defaultRate` makes `play()` resume at the listener's speed. The old engines set
        // `rate` directly, which both starts playback and sets the speed, so a rate chosen
        // while paused was silently dropped on resume.
        player.defaultRate = playbackRate
        isHurrying = false
        player.play()
        isPlaying = true
        waitingChanged()
        // An item that failed before the play has nothing more to announce. Not at once: the
        // caller has yet to note that it is playing.
        Task { [weak self] in self?.checkForFailure() }
    }

    public func pause() {
        isHurrying = false
        player.pause()
        isPlaying = false
        waitingChanged()
    }

    public func togglePlayback() {
        if isPlaying { pause() } else { play() }
    }

    /// A seek playback makes by itself. Silent until it lands: AVFoundation plays on from the
    /// old position while it looks for the new one, which let a moment of skipped credits through.
    public func jump(to time: TimeInterval) {
        guard !tracks.isEmpty, time.isFinite else { return }
        player.isMuted = true
        seek(to: time)
    }

    /// Where playback is this instant, not at the last tick.
    public var livePosition: TimeInterval {
        guard seekInFlight == nil, let item = player.currentItem,
              let index = trackIndexByItem[ObjectIdentifier(item)] else { return currentTime }
        let withinTrack = item.currentTime().seconds
        return withinTrack.isFinite ? min(tracks[index].start + max(withinTrack, 0), duration) : currentTime
    }

    /// Seeks to a position in the book, crossing into another file when needed.
    public func seek(to time: TimeInterval) {
        guard !tracks.isEmpty else { return }
        // NaN has to be rejected before the clamp, not after: `max(NaN, 0)` is NaN, because
        // every comparison against NaN is false, so it would sail through into an invalid
        // CMTime and AVPlayer would raise on the seek.
        guard time.isFinite else {
            logger.warning("⚠️ AudiobookPlayer: Ignoring a seek to a non-finite time")
            return
        }
        let target = min(max(time, 0), duration)
        let index = trackIndex(at: target)

        if index != currentChapterIndex || player.currentItem == nil {
            moveQueue(to: index)
        }

        let withinTrack = max(target - tracks[index].start, 0)
        let cmTime = CMTime(seconds: withinTrack, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        // Exact seeks: someone re-reading a sentence cares more about landing on the right
        // words than about the seek being instant.
        let seek = SeekInFlight(target: target)
        seekInFlight = seek
        currentTime = target
        // AVFoundation raises when asked to report on a seek of an item it has not opened yet,
        // such as the first of a new queue. The next tick then notices the landing.
        if player.currentItem?.status == .readyToPlay {
            let id = seek.id
            player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor [weak self] in self?.settleSeek(id) }
            }
        } else {
            player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }

        isHurrying = false
        if isPlaying {
            player.defaultRate = playbackRate
            player.play()
        }
    }

    /// Makes `time` the end: what comes after it leaves the queue, and no tick is waited for to stop there. Called once
    /// the position is set, as a seek into another file queues the files again. False when nothing is left to play before
    /// it: the position is in a missing file, and the next one starts later or there is none.
    public func end(at time: TimeInterval) -> Bool {
        guard let last = tracks.lastIndex(where: { $0.start < time }), last >= currentChapterIndex else { return false }
        let end = min(time, tracks[last].end)
        guard end > currentTime else { return false }
        for item in player.items() {
            guard let index = trackIndexByItem[ObjectIdentifier(item)] else { continue }
            if index > last { player.remove(item) }
            if index == last {
                item.forwardPlaybackEndTime = CMTime(
                    seconds: end - tracks[last].start, preferredTimescale: CMTimeScale(NSEC_PER_SEC)
                )
            }
        }
        tracks.removeSubrange((last + 1)...)
        duration = end
        return true
    }

    /// The seek landed, or no longer matters. `id` names the one that did: a newer seek ends the
    /// one before it, whose report must not settle the newer.
    private func settleSeek(_ id: UUID? = nil) {
        if let id, seekInFlight?.id != id { return }
        seekInFlight = nil
        player.isMuted = false
    }

    public func skipForward(_ seconds: TimeInterval = 15) {
        seek(to: currentTime + seconds)
    }

    public func skipBackward(_ seconds: TimeInterval = 15) {
        seek(to: currentTime - seconds)
    }

    /// The listener's own volume, between 0 and 1: this app's, not the device's.
    public var volume: Float = 1 { didSet { applyVolume() } }
    /// How much of it is left as the sleep timer runs out. 1 whenever none is.
    private var fade: Float = 1

    public func fade(to fade: Float) {
        self.fade = fade
        applyVolume()
    }

    private func applyVolume() {
        player.volume = min(max(volume, 0), 1) * min(max(fade, 0), 1)
    }

    public func setPlaybackRate(_ rate: Float) {
        guard rate.isFinite, rate > 0 else { return }
        playbackRate = rate
        isHurrying = false
        player.defaultRate = rate
        // Assigning `rate` on a paused player would start it, so only a playing one is retimed.
        if isPlaying {
            player.rate = rate
        }
    }

    /// Plays faster than the listener's speed until `endHurry`. A play, pause, seek or change of
    /// speed ends it too. False when nothing is playing to be hurried.
    public func hurry(at rate: Float) -> Bool {
        guard isPlaying, !isBuffering, seekInFlight == nil, player.currentItem != nil else { return false }
        isHurrying = true
        player.rate = rate
        return true
    }

    /// Back to the listener's speed. False when something else ended it before.
    @discardableResult
    public func endHurry() -> Bool {
        guard isHurrying else { return false }
        isHurrying = false
        if isPlaying { player.rate = playbackRate }
        return true
    }

    /// Jumps to the start of a chapter.
    public func playChapter(at index: Int) {
        guard tracks.indices.contains(index) else { return }
        seek(to: tracks[index].start)
    }

    // MARK: - Timeline

    /// Index of the track covering `time`, clamped to the book.
    public func trackIndex(at time: TimeInterval) -> Int {
        Self.trackIndex(at: time, in: tracks)
    }

    /// Pure so it can be exercised without a player or an audio file.
    public nonisolated static func trackIndex(at time: TimeInterval, in tracks: [AudiobookTrack]) -> Int {
        guard !tracks.isEmpty else { return 0 }
        if let index = tracks.firstIndex(where: { time >= $0.start && time < $0.end }) {
            return index
        }
        // A missing chapter file leaves a hole in the timeline. Landing in one
        // continues from the next file there is, rather than jumping to the end of the book.
        if let next = tracks.firstIndex(where: { $0.start > time }) {
            return next
        }
        return tracks.count - 1
    }

    // MARK: - Progress

    private func addObservers() {
        removeObservers()
        // The queue advances on its own, so the item carried by the notification is the only
        // reliable way to name the track that ended once the callback runs.
        itemObservers.append(NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            // Only the identity crosses into the actor: `AVPlayerItem` is not `Sendable`.
            guard let item = notification.object as? AVPlayerItem else { return }
            let key = ObjectIdentifier(item)
            MainActor.assumeIsolated {
                guard let self, let index = self.trackIndexByItem[key] else { return }
                self.onTrackEnded?(index)
                // The periodic observer is timed against the current item, so once the last
                // one ends and the queue holds nothing it stops firing: the notification is
                // the only signal the book actually reached its end.
                if index == self.tracks.count - 1 { self.finishBook() }
            }
        })
        // The rest of a file did not come, such as a network gone for good. The item says so
        // here and nowhere else: it had been ready to play.
        itemObservers.append(NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let item = notification.object as? AVPlayerItem else { return }
            let key = ObjectIdentifier(item)
            MainActor.assumeIsolated {
                guard let self, self.trackIndexByItem[key] != nil else { return }
                self.fail(reason: "stopped before its end")
            }
        })
        // Told on whichever thread the change happened on.
        statusObservers = [
            player.observe(\.timeControlStatus) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.waitingChanged() }
            },
            player.observe(\.currentItem?.status) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.checkForFailure() }
            }
        ]
        let interval = CMTime(seconds: 0.25, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        // Delivered on the main queue, which is already where this class lives.
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func removeObservers() {
        itemObservers.forEach(NotificationCenter.default.removeObserver)
        itemObservers.removeAll()
        statusObservers.forEach { $0.invalidate() }
        statusObservers.removeAll()
        guard let timeObserver else { return }
        player.removeTimeObserver(timeObserver)
        self.timeObserver = nil
    }

    /// Settles the player at the end of the book, once: `isPlaying` is the guard, so the tick
    /// and the end-of-item notification cannot both report the same ending.
    private func finishBook() {
        guard isPlaying else { return }
        isPlaying = false
        currentTime = duration
        onPlaybackEnded?()
    }

    /// Playback cannot go on: "playing" has to stop being claimed for something silent.
    private func fail(reason: String) {
        guard isPlaying else { return }
        logger.error("❌ AudiobookPlayer: Playback failed: \(reason)")
        pause()
        onPlaybackFailed?()
    }

    private func checkForFailure() {
        guard let item = player.currentItem, item.status == .failed else { return }
        fail(reason: item.error?.localizedDescription ?? "unknown")
    }

    private func waitingChanged() {
        guard isPlaying, player.timeControlStatus == .waitingToPlayAtSpecifiedRate else {
            bufferingTask?.cancel()
            bufferingTask = nil
            setBuffering(false)
            return
        }
        guard bufferingTask == nil else { return }
        bufferingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.setBuffering(true)
        }
    }

    private func setBuffering(_ value: Bool) {
        guard isBuffering != value else { return }
        isBuffering = value
        onBufferingChanged?()
    }

    private func tick() {
        guard !tracks.isEmpty else { return }
        guard let item = player.currentItem,
              let index = trackIndexByItem[ObjectIdentifier(item)] else {
            // Queue drained: the book played through to its end. Far from it, the queue dropped
            // files it could not play, which is no Finish.
            if duration - currentTime <= Self.endSlack {
                finishBook()
            } else {
                fail(reason: "nothing left to play")
            }
            return
        }
        // A file that cannot be decoded fails here rather than at load.
        guard item.status != .failed else {
            checkForFailure()
            return
        }

        let withinTrack = item.currentTime().seconds
        guard withinTrack.isFinite else { return }
        let position = min(tracks[index].start + max(withinTrack, 0), duration)
        if let seek = seekInFlight {
            // Still at the old position: reporting it sent the scrubber back for a moment.
            // An item not open yet stands at its start, for as long as the network takes.
            let isLate = item.status == .readyToPlay && ContinuousClock.now - seek.started > Self.longestSeek
            guard abs(position - seek.target) < 1 || isLate else { return }
            settleSeek()
        }
        // The queue advances on its own, so noticing the new chapter here is all it takes —
        // no transition step, no flag, no observer to move.
        currentChapterIndex = index
        let previous = currentTime
        currentTime = position
        onTick?(previous, currentTime)
    }
}
