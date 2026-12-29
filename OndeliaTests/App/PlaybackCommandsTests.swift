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

    @Test("A pause reaches the audiobook that waits behind the summary")
    func pauseBehindTheSummary() async {
        _ = load()
        defer { audio.unload() }
        audio.isSetAside = true
        await PlaybackCommands.setPlaying(false)
        #expect(!audio.isSetAside)
    }
}
