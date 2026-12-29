import Foundation
import LibraryModels
import Testing
@testable import Isora

/// Transport requests that arrive while a book is still loading. Every one of these used to be
/// dropped on the floor: the player does not exist yet, and nothing remembered the request.
@MainActor
@Suite("Pending transport during a load", .serialized)
struct PendingTransportTests {

    /// The manager is a singleton other suites have already played with, so each test starts
    /// from a torn-down one rather than from whatever was left behind.
    private func idleManager() -> GlobalAudioManager {
        let manager = GlobalAudioManager.shared
        manager.unload()
        return manager
    }

    @Test("A seek during a load is remembered for the player that is coming")
    func seekDuringLoadIsQueued() {
        let manager = idleManager()
        manager.isLoading = true

        manager.seek(to: 42)

        #expect(manager.pendingSeek == 42)
        manager.isLoading = false
        manager.pendingSeek = nil
    }

    @Test("A seek with nothing loading is dropped rather than queued")
    func seekWithoutLoadIsIgnored() {
        let manager = idleManager()

        manager.seek(to: 42)

        #expect(manager.pendingSeek == nil)
    }

    @Test("Pausing during a load cancels the playback it was queued to start")
    func pauseClearsQueuedPlayback() {
        let manager = idleManager()
        manager.isLoading = true
        manager.resumePlayback()
        #expect(manager.pendingAutoplay)

        manager.pausePlayback()

        #expect(manager.pendingAutoplay == false)
        manager.isLoading = false
    }

    @Test("The summary opened during a load holds back the playback it was to start, until it closes")
    func summaryHoldsQueuedPlayback() {
        let manager = idleManager()
        manager.isLoading = true
        manager.resumePlayback()

        manager.setAside()
        #expect(!manager.pendingAutoplay)
        manager.takeUpAgain()
        #expect(manager.pendingAutoplay)
        #expect(!manager.isSetAside)

        manager.unload()
    }

    @Test("Nothing to go on with, closing the summary starts nothing")
    func summaryOverSilence() {
        let manager = idleManager()
        manager.isLoading = true

        manager.setAside()
        manager.takeUpAgain()

        #expect(!manager.pendingAutoplay)
        manager.unload()
    }

    @Test("Paused from headphones behind the summary, the audiobook does not go on when it closes")
    func pausedBehindTheSummary() {
        let manager = idleManager()
        manager.isLoading = true
        manager.resumePlayback()
        manager.setAside()

        manager.remotePause()
        manager.takeUpAgain()

        #expect(!manager.pendingAutoplay)
        manager.unload()
    }

    /// A passage is played again, and the audiobook is to go on after it.
    private func playPassage(over manager: GlobalAudioManager) throws {
        let audiobook = AudiobookModel(title: "Fixture", duration: 3_600, currentPosition: 10)
        audiobook.fileURL = try #require(Bundle(for: TestBundleAnchor.self).url(forResource: "sample", withExtension: "m4a")).path
        manager.isLoading = true
        manager.resumePlayback()
        PassagePlayer.shared.toggle(audiobook, from: 0)
        try #require(PassagePlayer.shared.passage != nil)
    }

    @Test("The sleep timer runs out during a passage: it stops, and the audiobook does not go on after it")
    func sleepTimerDuringPassage() throws {
        let manager = idleManager()
        defer { manager.unload() }
        try playPassage(over: manager)

        manager.sleepTimerRanOut()

        #expect(PassagePlayer.shared.passage == nil)
        #expect(!manager.pendingAutoplay)
    }

    @Test("An audiobook deleted during one of its passages is heard no more")
    func unloadDuringPassage() throws {
        let manager = idleManager()
        try playPassage(over: manager)

        manager.unload()

        #expect(PassagePlayer.shared.passage == nil)
        #expect(!manager.pendingAutoplay)
    }
}
