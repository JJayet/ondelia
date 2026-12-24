import Foundation
import LibraryModels
import Playback

extension AudiobookPlayer {
    /// Loads an audiobook of the library from its files on the device. Returns false when it has
    /// none that play, or when something else was loaded meanwhile.
    @discardableResult
    func load(_ audiobook: AudiobookModel) async -> Bool {
        guard let url = audiobook.resolvedFileURL else {
            Log.audio.error("❌ AudiobookPlayer: No resolved file URL")
            return false
        }
        return await load(at: url, fallbackDuration: audiobook.duration)
    }
}
