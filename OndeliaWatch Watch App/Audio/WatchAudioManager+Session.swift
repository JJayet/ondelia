import AVFoundation
import Foundation
import LibraryModels
import MediaPlayer
import NowPlayingShared

/// Audio session, the system Now Playing screen and the shared store the complication reads.
extension WatchAudioManager {
    /// watchOS only plays long-form audio to a Bluetooth route, and `activate()` is what puts
    /// the route picker on screen. A throw here means the listener has no headphones connected.
    ///
    /// Asked for on every play, not once: the route goes away with the headphones and the session
    /// with it, so a cached "already activated" would leave the watch playing to nothing.
    func activateAudioSession() async -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
            try await session.activate()
            setNeedsHeadphones(false)
            installRemoteCommands()
            observeAudioSession()
            return true
        } catch {
            Log.audio.error("❌ WatchAudioManager: audio session refused: \(error.localizedDescription)")
            setNeedsHeadphones(true)
            return false
        }
    }

    /// Calls, alarms and headphones taken off. AVFoundation stops the sound by itself; without
    /// this the watch would go on counting it as playing.
    private func observeAudioSession() {
        guard sessionObservers.isEmpty else { return }
        let center = NotificationCenter.default
        sessionObservers = [
            center.addObserver(
                forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
            ) { notification in
                let info = notification.userInfo
                let type = (info?[AVAudioSessionInterruptionTypeKey] as? UInt)
                    .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                let shouldResume = (info?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
                Task { @MainActor in
                    WatchAudioManager.shared.handleInterruption(type, shouldResume: shouldResume)
                }
            },
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
            ) { notification in
                let reason = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                    .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
                guard reason == .oldDeviceUnavailable else { return }
                Task { @MainActor in WatchAudioManager.shared.pause() }
            }
        ]
    }

    func handleInterruption(_ type: AVAudioSession.InterruptionType?, shouldResume: Bool) {
        switch type {
        case .began:
            guard player.isPlaying else { return }
            pause()
            wasInterrupted = true
        case .ended:
            guard wasInterrupted else { return }
            wasInterrupted = false
            if shouldResume { play() }
        default:
            break
        }
    }

    // MARK: - Now Playing

    func updateNowPlaying() {
        guard let book = currentBook else {
            NowPlayingSharedStore.write(book: nil, isPlaying: false, currentTime: 0, duration: 0, cover: nil)
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        let chapter = currentChapter
        let duration = isReady ? player.duration : book.duration
        NowPlayingSharedStore.write(
            book: NowPlayingBook(id: book.id, title: book.title, author: book.author),
            isPlaying: player.isPlaying,
            currentTime: position,
            duration: duration,
            cover: book.coverImageData,
            playbackRate: player.playbackRate,
            chapter: chapter.map {
                NowPlayingChapter(
                    title: $0.title, number: Int($0.chapterNumber), start: $0.startTime, end: $0.endTime
                )
            }
        )
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: book.title ?? AudiobookModel.unknownTitle,
            MPMediaItemPropertyArtist: book.author ?? AudiobookModel.unknownAuthor,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? Double(player.playbackRate) : 0
        ]
    }

    // MARK: - Remote commands

    /// Registered once, the first time the session comes up: the targets outlive every book.
    private func installRemoteCommands() {
        guard !remoteCommandsInstalled else { return }
        remoteCommandsInstalled = true
        let center = MPRemoteCommandCenter.shared()
        applyRemoteSkipIntervals()

        center.playCommand.addTarget { _ in Self.perform { $0.play() } }
        center.pauseCommand.addTarget { _ in Self.perform { $0.pause() } }
        center.togglePlayPauseCommand.addTarget { _ in Self.perform { $0.toggle() } }
        center.skipForwardCommand.addTarget { _ in Self.perform { $0.skipForward() } }
        center.skipBackwardCommand.addTarget { _ in Self.perform { $0.skipBackward() } }
    }

    /// Called on install and whenever a snapshot changes the phone's setting.
    func applyRemoteSkipIntervals() {
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: PhoneSyncService.shared.skipForwardSeconds)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: PhoneSyncService.shared.skipBackSeconds)]
    }

    /// The command targets are called on an arbitrary queue, so they only ever schedule work.
    private static func perform(
        _ body: @escaping @MainActor (WatchAudioManager) -> Void
    ) -> MPRemoteCommandHandlerStatus {
        Task { @MainActor in body(WatchAudioManager.shared) }
        return .success
    }
}
