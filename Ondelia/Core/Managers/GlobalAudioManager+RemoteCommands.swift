import Foundation
import LibraryModels
import MediaPlayer
import UIKit

extension GlobalAudioManager {
    /// Registers the lock screen and Control Center transport controls.
    ///
    /// `MPRemoteCommandCenter` is a singleton, so these targets are registered once for the app.
    /// Both old engines added their own on every `init` and only removed them in `deinit`, so
    /// switching books left stale targets pointing at dead engines.
    func setupRemoteCommands() {
        guard remoteCommandTargets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()

        // Through `+Recap`: "Previously…" can come first, and these drive it while it plays.
        addCommand(center.playCommand) { $0.remotePlay() }
        addCommand(center.pauseCommand) { $0.remotePause() }
        addCommand(center.togglePlayPauseCommand) { $0.remoteToggle() }

        addSkipCommand(center.skipForwardCommand) { $0.skipForward($1) }
        addSkipCommand(center.skipBackwardCommand) { $0.skipBackward($1) }

        addCommand(center.nextTrackCommand) { $0.remoteTrackButton(.next) }
        addCommand(center.previousTrackCommand) { $0.remoteTrackButton(.previous) }

        // The bar may span the chapter, so its position is relative to where the span starts.
        addPositionCommand(center.changePlaybackPositionCommand) { $0.seek(to: $0.nowPlayingSpan().lowerBound + $1) }

        applyRemoteSkipInterval()
        applyRemoteScrubbing()
    }

    enum TrackButton { case next, previous }

    /// A press on a car's or headphones' own button, which does what the listener chose.
    func trackButtonPressed(_ button: TrackButton, does action: TrackButtons = .current) {
        switch (action, button) {
        case (.seconds, .next): skipForward()
        case (.seconds, .previous): skipBackward()
        case (.chapter, .next): skipToNextChapter()
        case (.chapter, .previous): skipToPreviousChapter()
        }
    }

    /// Settings key: off, dragging the lock screen and Control Center bar no longer seeks.
    /// iOS offers no way to hide the bar itself, only to stop it from moving the book.
    static let remoteScrubbingKey = "player.remoteScrubbing"

    func applyRemoteScrubbing() {
        MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled =
            UserDefaults.standard.object(forKey: Self.remoteScrubbingKey) as? Bool ?? true
    }

    /// The lock screen shows the interval in its button glyph, so it has to be re-published
    /// whenever the setting changes — `setupRemoteCommands` runs before `ThemeManager` has
    /// even finished loading its defaults.
    func applyRemoteSkipInterval() {
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: ThemeManager.shared.skipForwardInterval.seconds)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: ThemeManager.shared.skipBackInterval.seconds)]
    }

    // MARK: - Registration
    //
    // Remote command handlers are delivered on an arbitrary queue — MediaPlayer promises
    // nothing about the thread — so each one hops to the main actor rather than asserting it
    // is already there. Anything the handler needs off the event is read before the hop,
    // because `MPRemoteCommandEvent` is not Sendable.

    private func addCommand(
        _ command: MPRemoteCommand,
        _ handler: @escaping @MainActor (GlobalAudioManager) -> Void
    ) {
        let target = command.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                handler(self)
            }
            return .success
        }
        remoteCommandTargets.append((command, target))
    }

    private func addSkipCommand(
        _ command: MPSkipIntervalCommand,
        _ handler: @escaping @MainActor (GlobalAudioManager, TimeInterval) -> Void
    ) {
        let target = command.addTarget { [weak self] event in
            let interval = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in
                guard let self else { return }
                handler(self, interval)
            }
            return .success
        }
        remoteCommandTargets.append((command, target))
    }

    private func addPositionCommand(
        _ command: MPChangePlaybackPositionCommand,
        _ handler: @escaping @MainActor (GlobalAudioManager, TimeInterval) -> Void
    ) {
        let target = command.addTarget { [weak self] event in
            guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else {
                return .commandFailed
            }
            Task { @MainActor in
                guard let self else { return }
                handler(self, position)
            }
            return .success
        }
        remoteCommandTargets.append((command, target))
    }

    // MARK: - Now Playing

    /// Publishes the book itself. Called once per load, so the artwork is not rebuilt on
    /// every position update.
    func setupNowPlayingInfo(for audiobook: AudiobookModel) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: audiobook.title ?? "",
            MPMediaItemPropertyArtist: audiobook.author ?? "",
            MPMediaItemPropertyPlaybackDuration: getDuration(),
            MPNowPlayingInfoPropertyIsLiveStream: false
        ]
        if let image = CoverImageCache.image(for: audiobook) {
            info[MPMediaItemPropertyArtwork] = Self.artwork(for: image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// The title, author or cover of an audiobook was edited: the lock screen and widgets follow.
    func detailsDidChange(of audiobook: AudiobookModel) {
        guard currentAudiobook?.id == audiobook.id, player != nil else { return }
        setupNowPlayingInfo(for: audiobook)
        updateNowPlayingInfo()
        publishPlaybackSnapshot(reloadTimeline: true)
    }

    /// Builds the artwork outside any actor.
    ///
    /// `MPMediaItemArtwork` keeps the request handler and calls it later on MediaPlayer's own
    /// queue. Declared inside a main-actor member the closure inherits that isolation, and the
    /// first call from MediaPlayer trips Swift's executor check and traps. Nothing here needs
    /// the main actor: it draws an image and hands it back.
    ///
    /// Drawn at the size asked for: CarPlay's dashboard tile asks for a small one and showed the
    /// placeholder note when handed the full cover. A tall cover is asked for as a square: cropped
    /// to it, as the Library does. Never with more pixels than the cover has.
    nonisolated static func artwork(for image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { size in
            guard size.width > 0, size.height > 0, size != image.size else { return image }
            let fill = max(size.width / image.size.width, size.height / image.size.height)
            let drawn = CGSize(width: image.size.width * fill, height: image.size.height * fill)
            let format = UIGraphicsImageRendererFormat.preferred()
            format.scale = min(format.scale, max(image.scale / fill, 1))
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(
                    x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                    width: drawn.width, height: drawn.height
                ))
            }
        }
    }

    /// Wipes the system's Now Playing entry, for when the book it described is gone.
    func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Publishes position and rate. Cheap enough to call on every state change.
    func updateNowPlayingInfo() {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        if let recap = RecapPlayer.shared.nowPlayingInfo {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info.merging(recap) { $1 }
            return
        }
        // A streamed book's cover can land after the load published the book without one.
        if info[MPMediaItemPropertyArtwork] == nil, let book = currentAudiobook,
           let image = CoverImageCache.image(for: book) {
            info[MPMediaItemPropertyArtwork] = Self.artwork(for: image)
        }
        let span = nowPlayingSpan()
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = getCurrentTime() - span.lowerBound
        info[MPMediaItemPropertyPlaybackDuration] = span.upperBound - span.lowerBound
        info[MPNowPlayingInfoPropertyPlaybackRate] = playbackState == .playing && !isBuffering ? getPlaybackRate() : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// What the lock screen bar spans: the same as the player's bar, so the chapter around the
    /// playhead unless the listener switched the player to the whole book.
    func nowPlayingSpan() -> ClosedRange<TimeInterval> {
        Self.nowPlayingSpan(
            at: getCurrentTime(),
            duration: getDuration(),
            chapters: currentAudiobook?.sortedChapters ?? [],
            scrubsBook: UserDefaults.standard.bool(forKey: Self.scrubsBookKey)
        )
    }

    static func nowPlayingSpan(
        at time: TimeInterval,
        duration: TimeInterval,
        chapters: [ChapterModel],
        scrubsBook: Bool
    ) -> ClosedRange<TimeInterval> {
        (scrubsBook ? nil : chapters.span(at: time)) ?? 0...max(duration, 0)
    }
}
