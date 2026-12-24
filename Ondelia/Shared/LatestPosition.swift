import Foundation
import LibraryModels

extension AudiobookModel {
    /// Where the listener is, for showing: up to the last few seconds for the audiobook that is
    /// playing, which the library itself hears about every ten minutes (see
    /// `GlobalAudioManager.progressTick`), and the saved position for every other one.
    ///
    /// Not the player's clock (`GlobalAudioManager.position(in:)`): that one ticks four times a
    /// second, and so would every view reading it.
    @MainActor var latestPosition: TimeInterval {
        let audio = GlobalAudioManager.shared
        guard audio.currentAudiobook?.id == id else { return currentPosition }
        return audio.unsavedPosition ?? currentPosition
    }

    /// `latestPosition` as a share of the audiobook, 0...1. Sorting wants `progressFraction`,
    /// which does not move while an audiobook plays.
    @MainActor var latestProgress: Double {
        guard !isFinished else { return 1 }
        guard duration > 0 else { return 0 }
        return min(max(latestPosition / duration, 0), 1)
    }
}
