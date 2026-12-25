import Foundation

// MARK: - The app's outbound adapters
extension ListenerState {
    static let shared = ListenerState(
        store: .shared,
        statistics: .shared,
        outbound: [.audiobookShelf, .hardcover, .watch, .player, .upNext, .library]
    )
}

extension ListenerState.Outbound {
    /// No-op unless the audiobook is linked to a signed-in server; throttles itself.
    static let audiobookShelf = Self(source: .server) { accepted in
        AudiobookShelfService.shared.pushProgress(for: accepted.audiobook)
    }

    /// No-op unless the audiobook has a Hardcover link; throttles itself. Unmarking by hand
    /// reopens the read the Finish closed, as it retracts the Finish itself.
    static let hardcover = Self(source: nil) { accepted in
        if accepted.change == .unfinish, accepted.source == .listener {
            HardcoverService.shared.reopenRead(for: accepted.audiobook)
        }
        Task { await HardcoverService.shared.syncProgress(for: accepted.audiobook) }
    }

    /// The playback tick is throttled for the watch; anything else is news straight away.
    static let watch = Self(source: .watch) { accepted in
        if accepted.source == .player {
            WatchSyncService.shared.phoneDidPersistProgress(for: accepted.audiobook)
        } else {
            WatchSyncService.shared.pushSnapshot()
        }
    }

    /// Moves the player to a position that arrived from elsewhere, but only when it is showing
    /// this audiobook and silent: seeking under a playing listener is worse than a few seconds
    /// of drift. Otherwise the next tick would write the player's stale time back over it.
    /// The exception is a book that opened a moment ago, ahead of its server's answer.
    static let player = Self(source: .player) { accepted in
        switch accepted.change {
        case .position, .seek, .reset: break
        // Unmarking by hand rewinds to the start, which the player has to follow.
        case .unfinish where accepted.source == .listener: break
        case .finish, .unfinish: return
        }
        let audio = GlobalAudioManager.shared
        guard audio.currentAudiobook?.id == accepted.audiobook.id,
              !audio.isPlaying() || (accepted.source == .server && audio.awaitsServerPosition),
              let player = audio.player else { return }
        // The player itself, not `audio.seek`: that persists, which would stamp this position
        // as a fresh local write and echo it back out.
        player.seek(to: accepted.audiobook.currentPosition)
        audio.hasPlayedToPosition = false
        audio.updateNowPlayingInfo()
        audio.publishPlaybackSnapshot()
    }

    /// A Finish takes the audiobook out of Up Next, where being interrupted put it: it would
    /// otherwise play again.
    static let upNext = Self(source: nil) { accepted in
        guard accepted.finishedChanged, accepted.audiobook.isFinished else { return }
        PlayQueue.shared.remove(accepted.audiobook)
    }

    /// Finished audiobooks sort and filter differently; a position alone does not reorder.
    static let library = Self(source: nil) { accepted in
        guard accepted.finishedChanged else { return }
        AudiobookManager.shared.refreshAudiobooks()
    }
}
