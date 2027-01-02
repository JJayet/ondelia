import Foundation
import AVFoundation
import LibraryModels
import Testing
@testable import Isora

/// Loads the real 2.5 s AAC fixture into the shared manager and waits for it to be ready.
/// The model claims an hour, so a position written mid-file is never near enough the end to
/// count as a Finish.
@MainActor
func loadFixtureBook(into manager: GlobalAudioManager) async throws -> AudiobookModel {
    manager.unload()
    let book = try fixtureBook("Fixture")
    manager.loadAudiobook(book)
    try #require(await waitUntil(timeout: 5) { manager.isReady && manager.player != nil })
    return book
}

/// An audiobook whose file is there to play.
@MainActor
func fixtureBook(_ title: String) throws -> AudiobookModel {
    let book = AudiobookModel(title: title, author: "Test", duration: 3600)
    book.fileURL = try #require(Bundle(for: TestBundleAnchor.self).url(forResource: "sample", withExtension: "m4a")).path
    return book
}

/// Interruptions and route changes, driven by posting the notifications AVAudioSession posts.
/// Serialized: the manager and the audio session are both process-wide. Pauses are awaited for
/// well under the fixture's 2.5 s, so the book ending on its own cannot pass for one.
@MainActor
@Suite("GlobalAudioManager audio session", .serialized)
struct GlobalAudioManagerAudioSessionTests {
    private let manager = GlobalAudioManager.shared

    private func startPlaying() async throws {
        _ = try await loadFixtureBook(into: manager)
        manager.resumePlayback()
        let isPlaying = await waitUntil { manager.isPlaying() }
        try #require(isPlaying)
    }

    private func interrupt(_ type: AVAudioSession.InterruptionType, shouldResume: Bool = false) {
        var info: [AnyHashable: Any] = [AVAudioSessionInterruptionTypeKey: type.rawValue]
        if shouldResume {
            info[AVAudioSessionInterruptionOptionKey] = AVAudioSession.InterruptionOptions.shouldResume.rawValue
        }
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: info)
    }

    private func changeRoute(_ reason: AVAudioSession.RouteChangeReason) {
        NotificationCenter.default.post(
            name: AVAudioSession.routeChangeNotification,
            object: nil,
            userInfo: [AVAudioSessionRouteChangeReasonKey: reason.rawValue]
        )
    }

    @Test("Headphones pulled out behind the summary, the audiobook does not go on through the speaker")
    func headphonesPulledOutBehindTheSummary() async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.setAside()
        #expect(manager.isSetAside && !manager.isPlaying())
        changeRoute(.oldDeviceUnavailable)
        #expect(await waitUntil(timeout: 0.5) { !manager.isSetAside })
        manager.takeUpAgain()
        #expect(!manager.isPlaying())
    }

    @Test("A call taken behind the summary, the audiobook still goes on when it closes")
    func callBehindTheSummary() async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.setAside()
        // Nothing changes that could be waited for: called rather than posted.
        manager.handleInterruption(type: .began, shouldResume: false)
        manager.handleInterruption(type: .ended, shouldResume: true)
        #expect(manager.isSetAside && !manager.isPlaying())
        manager.takeUpAgain()
        #expect(await waitUntil { manager.isPlaying() })
    }

    @Test("The summary closed during a call, the audiobook goes on after the call, unless paused since", arguments: [false, true])
    func summaryClosedDuringACall(isPausedSince: Bool) async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.setAside()
        manager.handleInterruption(type: .began, shouldResume: false)
        manager.takeUpAgain()
        #expect(!manager.isPlaying() && manager.playbackState == .paused)
        if isPausedSince { manager.remotePause() }
        manager.handleInterruption(type: .ended, shouldResume: true)
        if isPausedSince {
            #expect(!manager.isPlaying() && !manager.pendingAutoplay)
        } else {
            #expect(await waitUntil { manager.isPlaying() })
        }
    }

    @Test("The summary opened during a call, the audiobook waits for both to be over", arguments: [true, false])
    func summaryDuringACall(callEndsFirst: Bool) async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.handleInterruption(type: .began, shouldResume: false)
        manager.setAside()
        #expect(!manager.isPlaying())
        if callEndsFirst {
            manager.handleInterruption(type: .ended, shouldResume: true)
            #expect(!manager.isPlaying())
            manager.takeUpAgain()
        } else {
            manager.takeUpAgain()
            #expect(!manager.isPlaying())
            manager.handleInterruption(type: .ended, shouldResume: true)
        }
        #expect(await waitUntil { manager.isPlaying() })
    }

    @Test("Paused during a call, the audiobook does not go on after it", arguments: [true, false])
    func pausedDuringACall(isBehindTheSummary: Bool) async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.handleInterruption(type: .began, shouldResume: false)
        manager.remotePause()
        if isBehindTheSummary { manager.setAside() }
        manager.handleInterruption(type: .ended, shouldResume: true)
        if isBehindTheSummary { manager.takeUpAgain() }
        #expect(!manager.isPlaying() && !manager.pendingAutoplay)
    }

    @Test("Downloaded behind the summary, the audiobook still goes on when it closes")
    func reloadedBehindTheSummary() async throws {
        try await startPlaying()
        defer { manager.unload() }

        manager.setAside()
        manager.reloadCurrentBook()
        #expect(manager.isSetAside)
        #expect(await waitUntil(timeout: 5) { manager.isReady && !manager.isPlaying() })
        manager.takeUpAgain()
        #expect(await waitUntil { manager.isPlaying() })
    }

    @Test("An interruption pauses, and its end resumes when the system says so")
    func interruptionPausesThenResumes() async throws {
        try await startPlaying()
        defer { manager.unload() }

        interrupt(.began)
        #expect(await waitUntil(timeout: 0.5) { manager.playbackState == .paused })
        #expect(manager.isPlaying() == false)

        interrupt(.ended, shouldResume: true)
        #expect(await waitUntil { manager.playbackState == .playing })
        #expect(manager.isPlaying())
    }

    @Test("An interruption that ends without shouldResume stays paused")
    func interruptionWithoutResumeStaysPaused() async throws {
        try await startPlaying()
        defer { manager.unload() }

        interrupt(.began)
        #expect(await waitUntil(timeout: 0.5) { manager.playbackState == .paused })

        interrupt(.ended)
        try await Task.sleep(for: .milliseconds(300))
        #expect(manager.playbackState == .paused)
        #expect(manager.isPlaying() == false)
    }

    @Test("An interruption while paused does not start playback when it ends")
    func interruptionWhilePausedDoesNotResume() async throws {
        _ = try await loadFixtureBook(into: manager)
        defer { manager.unload() }

        interrupt(.began)
        try await Task.sleep(for: .milliseconds(200))
        interrupt(.ended, shouldResume: true)
        try await Task.sleep(for: .milliseconds(300))

        #expect(manager.playbackState == .paused)
        #expect(manager.isPlaying() == false)
    }

    @Test("Headphones pulled out pause playback")
    func oldDeviceUnavailablePauses() async throws {
        try await startPlaying()
        defer { manager.unload() }

        changeRoute(.oldDeviceUnavailable)

        #expect(await waitUntil(timeout: 0.5) { manager.playbackState == .paused })
        #expect(manager.isPlaying() == false)
    }

    @Test("A new output appearing keeps playing")
    func newDeviceAvailableKeepsPlaying() async throws {
        try await startPlaying()
        defer { manager.unload() }

        changeRoute(.newDeviceAvailable)
        try await Task.sleep(for: .milliseconds(300))

        #expect(manager.playbackState == .playing)
        #expect(manager.isPlaying())
    }

    @Test("The audio server coming back after a crash gets a new player and session")
    func mediaServicesReset() async throws {
        try await startPlaying()
        defer { manager.unload() }
        let dead = try #require(manager.player)

        NotificationCenter.default.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil)

        #expect(await waitUntil(timeout: 5) { manager.player != nil && manager.player !== dead })
        #expect(await waitUntil(timeout: 5) { manager.playbackState == .playing })
    }
}
