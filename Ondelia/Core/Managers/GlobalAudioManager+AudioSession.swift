import Foundation
import AVFoundation

extension GlobalAudioManager {
    /// Configures the process-wide audio session once.
    ///
    /// There is one session per app, so this belongs to the manager rather than to a per-book
    /// player. Both old engines configured it on every load with different categories, modes
    /// and buffer sizes, so whichever engine loaded last won.
    ///
    /// The session calls run off the main actor: `setActive` is a round trip to the audio
    /// server and iOS flags it as a UI stall when made on the main thread. Awaited from the
    /// load task, which is asynchronous anyway.
    func activateAudioSession() async {
        guard !hasActivatedAudioSession else { return }
        hasActivatedAudioSession = await Task.detached(priority: .userInitiated) {
            Self.activateSession()
        }.value
    }

    /// After a dictation, which needed the session for the microphone.
    func takeBackAudioSession(resuming: Bool) async {
        hasActivatedAudioSession = false
        guard resuming else {
            // As after a launch: the next play turns it on, and other apps' audio plays on until then.
            audioSessionDeferred = true
            await Self.releaseSession()
            return
        }
        await activateAudioSession()
        resumePlayback()
    }

    @concurrent
    nonisolated private static func releaseSession() async {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated private static func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            // No options: `.allowAirPlay` and `.allowBluetoothA2DP` are only accepted with
            // `.playAndRecord` and make this call fail with paramErr (-50) here, while
            // `.playback` already routes to AirPlay and A2DP anyway.
            //
            // `.default` rather than `.spokenAudio`: the spoken-audio mode switches
            // spatialisation off, which flattens a Dolby Atmos book to plain stereo.
            try session.setCategory(.playback, mode: .default)
            configureSpatialAudio(session)
            try session.setActive(true)
            Log.audio.debug("✅ GlobalAudioManager: Audio session active")
            return true
        } catch {
            Log.audio.error("❌ GlobalAudioManager: Audio session setup failed: \(error)")
            // Minimal fallback: spokenAudio or the routing options can be refused, plain
            // playback is not.
            do {
                try session.setCategory(.playback)
                try session.setActive(true)
                Log.audio.debug("✅ GlobalAudioManager: Fallback audio session active")
                return true
            } catch {
                Log.audio.error("❌ GlobalAudioManager: Fallback audio session failed: \(error)")
                return false
            }
        }
    }

    /// Lets a multichannel (Dolby Digital Plus / Atmos) track reach the output as such instead
    /// of being downmixed to stereo first. Allowed to fail on its own: not worth losing
    /// playback over. Fixed versus head-tracked rendering is the listener's Control Center
    /// setting; iOS gives apps no say in it.
    nonisolated private static func configureSpatialAudio(_ session: AVAudioSession) {
        do {
            try session.setSupportsMultichannelContent(true)
        } catch {
            Log.audio.warning("⚠️ GlobalAudioManager: Multichannel content refused: \(error)")
        }
    }

    /// Subscribes to interruptions and route changes. Registered once, for the app: twice, each
    /// event would be answered twice.
    func observeAudioSession() {
        guard sessionObservers.isEmpty else { return }
        let center = NotificationCenter.default

        sessionObservers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let info = notification.userInfo
                let type = (info?[AVAudioSessionInterruptionTypeKey] as? UInt)
                    .flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                let shouldResume = (info?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) }
                    ?? false
                Task { @MainActor in
                    self?.handleInterruption(type: type, shouldResume: shouldResume)
                }
            }
        )

        sessionObservers.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let reason = (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                    .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
                Task { @MainActor in
                    self?.handleRouteChange(reason: reason)
                }
            }
        )

        sessionObservers.append(
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.handleMediaServicesReset() }
            }
        )
    }

    /// The system's audio server crashed and came back: every player and the session made before
    /// that are dead, and say nothing about it. Both are made again.
    private func handleMediaServicesReset() {
        Log.audio.error("❌ GlobalAudioManager: Media services were reset")
        hasActivatedAudioSession = false
        reloadCurrentBook()
    }

    func handleInterruption(type: AVAudioSession.InterruptionType?, shouldResume: Bool) {
        switch type {
        case .began:
            Log.audio.debug("🎵 GlobalAudioManager: Interrupted, pausing")
            isInterrupted = true
            PassagePlayer.shared.stop(goesOn: false)
            if RecapPlayer.shared.interrupt(resumes: true) { return }
            // Remember whether to come back, so an interruption does not look like the
            // listener pressing pause.
            let wasPlaying = playbackState == .playing
            // Behind the summary it is paused already, and still goes on when that closes.
            if !isSetAside { pausePlayback() }
            wasPlayingBeforeInterruption = wasPlaying
        case .ended:
            isInterrupted = false
            if shouldResume { RecapPlayer.shared.interruptionEnded() }
            defer { wasPlayingBeforeInterruption = false }
            guard shouldResume, wasPlayingBeforeInterruption else { return }
            // The summary was opened during the call: the audiobook waits for it to close.
            guard !isCovered else {
                isSetAside = true
                return
            }
            Log.audio.debug("🎵 GlobalAudioManager: Interruption ended, resuming")
            resumePlayback()
        default:
            break
        }
    }

    private func handleRouteChange(reason: AVAudioSession.RouteChangeReason?) {
        // Headphones pulled out: pause rather than switch to the speaker mid-sentence.
        guard reason == .oldDeviceUnavailable else { return }
        Log.audio.debug("🎧 GlobalAudioManager: Output disconnected, pausing")
        isSetAside = false
        PassagePlayer.shared.stop(goesOn: false)
        if RecapPlayer.shared.interrupt(resumes: false) { return }
        pausePlayback()
    }
}
