import Foundation
@testable import Isora
import LibraryModels
import Testing

/// What a widget, Control Center or a suggestion asks for.
@MainActor
@Suite("Playback commands", .serialized)
struct PlaybackCommandsTests {
    private let audio = GlobalAudioManager.shared

    private func load() -> AudiobookModel {
        audio.unload()
        let audiobook = AudiobookModel(title: "Emma", duration: 3_600)
        audio.currentAudiobook = audiobook
        return audiobook
    }

    @Test("An audiobook deleted since it was suggested is not found, rather than the one in the player")
    func deletedSinceSuggested() async {
        let loaded = load()
        defer { audio.unload() }
        #expect(await PlaybackCommands.book(identifier: UUID().uuidString, named: nil) == nil)
        #expect(await PlaybackCommands.book(identifier: nil, named: nil)?.id == loaded.id)
    }

    @Test("A pause reaches the audiobook that waits for the summary to close, or for a call to end", arguments: [true, false])
    func pauseWhileItWaits(isCall: Bool) async {
        _ = load()
        defer { audio.unload() }
        if isCall { audio.wasPlayingBeforeInterruption = true } else { audio.isSetAside = true }
        await PlaybackCommands.setPlaying(false)
        #expect(!audio.isWaiting)
    }

    @Test("What is asked while a passage plays is about the passage", arguments: [true, false])
    func passage(isToggle: Bool) async throws {
        let audiobook = load()
        defer { audio.unload() }
        audiobook.currentPosition = 10
        audiobook.fileURL = try #require(Bundle(for: TestBundleAnchor.self).url(forResource: "sample", withExtension: "m4a")).path
        // The command waits for the store: the passage could be over by then.
        await SwiftDataController.shared.whenLoaded()
        // Behind the summary, and during a call.
        (audio.isSetAside, audio.wasPlayingBeforeInterruption) = (true, true)
        PassagePlayer.shared.toggle(audiobook, from: 0)
        try #require(PassagePlayer.shared.passage != nil)
        if isToggle { await PlaybackCommands.perform(.toggle) } else { await PlaybackCommands.setPlaying(false) }
        #expect(PassagePlayer.shared.passage == nil)
        #expect(!audio.isWaiting && !audio.isPlaying() && !audio.pendingAutoplay)
    }
}
