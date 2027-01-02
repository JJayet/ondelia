import AudiobookShelfClient
import Foundation
import LibraryModels
import UIKit

/// What there is to show when an audiobook ends under the listener's eyes.
struct BookFinish {
    let book: AudiobookModel
    let next: LibraryEntry?
    /// The next one starts by itself after a while. Not when a sleep timer ended there.
    let startsNext: Bool
}

// MARK: - The end of an audiobook, and what follows it
extension GlobalAudioManager {
    /// The one in the player, unless it is finished: what another would be listened to after.
    var bookUnderway: AudiobookModel? { currentAudiobook.flatMap { $0.isFinished ? nil : $0 } }

    func handlePlaybackEnded() {
        Log.audio.debug("✅ GlobalAudioManager: Reached the end of the book")
        playbackState = .paused
        // Before the book can be deleted below.
        logListening()
        let library = AudiobookManager.shared
        // A collection that chains its books names the next one; the play queue is the fallback.
        // Decided before the book can be deleted below, which would take it out of its collections.
        let next = currentAudiobook.flatMap { library.nextEntry(after: $0) }
            ?? PlayQueue.shared.firstPlayable(in: library.audiobooks, after: currentAudiobook, where: library.isPlayable)
                .map(LibraryEntry.book)
        // Read before the delete below, whose unload cancels the timer.
        let sleepsHere = sleepChapterEnd != nil
        let finished = currentAudiobook
        // Deleting unloads this player; the next book below still starts.
        let isDeleted = finished != nil && UserDefaults.standard.bool(forKey: Self.deleteOnCompletionKey)
        if let finished {
            ListenerState.shared.apply(.finish, to: finished, from: .player)
            if isDeleted { library.deleteAudiobook(finished) }
        }
        playbackStateDidChange()
        // An end-of-chapter sleep timer in the last chapter counted to this very end.
        if sleepsHere { cancelSleepTimer() }
        // Someone is looking: the player tells them, then goes on by itself.
        if let finished, !isDeleted, isPlayerOpen, UIApplication.shared.applicationState == .active {
            bookFinish = BookFinish(book: finished, next: next, startsNext: !sleepsHere)
            return
        }
        if !sleepsHere, let next { play(next) }
    }

    /// Rolls into `next`, the way a playlist does. `startPlaybackAfterOpeningBook` plays as soon as the load
    /// finishes, via `pendingAutoplay`. `failed`: a server's audiobook could not be had, and its service says why.
    func play(_ next: LibraryEntry, orElse failed: @escaping @MainActor () -> Void = {}) {
        // Nothing plays until it is loaded: with the device locked, the system would suspend the app meanwhile.
        let time = BackgroundTime(named: "Next audiobook")
        func open(_ book: AudiobookModel) {
            loadAudiobook(book)
            startPlaybackAfterOpeningBook()
            let loading = loadTask
            Task {
                await loading?.value
                while player?.isBuffering == true { try? await Task.sleep(for: .milliseconds(500)) }
                time.end()
            }
        }
        switch next {
        case .server(let item):
            // A server series' next volume: streaming it makes it join the Library first.
            joining?.cancel()
            joining = AudiobookShelfService.shared.join(item, then: open) {
                time.end()
                // Another one took its place.
                guard !Task.isCancelled else { return }
                self.joining = nil
                failed()
            }
        case .book(let next):
            open(next)
        }
    }

    /// The player was closed on what it shows at the end: the next one starts, as it does with the player closed.
    func leaveFinish() {
        guard let finish = bookFinish else { return }
        bookFinish = nil
        // Asked for already, it is on its way.
        if finish.startsNext, let next = finish.next, joining == nil { play(next) }
    }

    /// Play was pressed on headphones or in a car while the end is on screen: that is for the next one. False when
    /// there is none.
    func goesOnToNext() -> Bool {
        // Asked for already, it is on its way.
        if joining != nil { return true }
        guard let next = bookFinish?.next, next.book?.id != currentAudiobook?.id else { return false }
        play(next)
        return true
    }

    /// The listener wants something else than the next one, or nothing.
    func dropNext() {
        joining?.cancel()
        (joining, bookFinish) = (nil, nil)
    }
}
