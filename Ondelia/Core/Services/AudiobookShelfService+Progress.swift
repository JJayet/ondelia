import AudiobookShelfClient
import Foundation
import LibraryModels

/// Keeps a linked book's position in step with the server, so the web client and other apps
/// resume where this one stopped, and the other way round. Streamed and downloaded books alike:
/// what links them is the item, not where the audio comes from.
extension AudiobookShelfService {
    struct PushedProgress: Equatable {
        let position: TimeInterval
        let isFinished: Bool
    }

    /// How much book time must pass before the position is pushed again while playing.
    /// Progress is also written locally on every seek, which is not a rate to send to a server.
    nonisolated static let progressPushInterval: TimeInterval = 30

    /// Whether a local position write is worth a request.
    ///
    /// Always when it is the last word — a pause, a seek while paused, a finish — since nothing
    /// follows it; otherwise once the book has moved `progressPushInterval` on. Never while a
    /// pull is pending or failed: the server may hold a newer position this one would overwrite.
    nonisolated static func shouldPush(
        _ next: PushedProgress,
        lastPushed: PushedProgress?,
        isPlaying: Bool,
        awaitingPull: Bool
    ) -> Bool {
        guard !awaitingPull else { return false }
        guard let lastPushed else { return true }
        // Marked read or unread: news even when the position did not move.
        if next.isFinished != lastPushed.isFinished { return true }
        let moved = abs(next.position - lastPushed.position)
        if moved < 1 { return false }
        if !isPlaying { return true }
        return moved >= progressPushInterval
    }

    /// How far a book can play on from where it opened while its server is still answering, and
    /// still count as standing there.
    nonisolated static let pullGrace: TimeInterval = 30

    /// How long a book whose pull failed waits before a push asks the server again.
    nonisolated static let pullRetryInterval: TimeInterval = 30

    nonisolated static func isPullRetryDue(lastAttempt: Date?, now: Date) -> Bool {
        now.timeIntervalSince(lastAttempt ?? .distantPast) >= pullRetryInterval
    }

    /// Off while the screenshots seed made-up listening onto a real account.
    static var syncsListening: Bool {
        #if DEBUG
        !ProcessInfo.processInfo.arguments.contains("--seed-showcase")
        #else
        true
        #endif
    }

    /// Whether this is the book playing. While another one does, nothing more follows for it.
    private func isPlaying(_ id: UUID) -> Bool {
        let audio = GlobalAudioManager.shared
        return audio.currentAudiobook?.id == id && audio.isPlaying()
    }

    /// Pushes the book's position when it has moved enough. Called on every progress write, and on
    /// the player's ticks in between with the position the library has yet to hear about.
    func pushProgress(for book: AudiobookModel, at livePosition: TimeInterval? = nil) {
        guard Self.syncsListening, let item = itemID(for: book), let (server, token) = session(forItem: item),
              book.duration > 0, !pushingProgress.contains(book.id) else { return }
        let position = min(max(livePosition ?? book.currentPosition, 0), book.duration)
        let next = PushedProgress(position: position, isFinished: book.isFinished)
        // Without a successful pull the server may hold a newer position: ask it first. That
        // includes a book not opened since the launch, which the watch or a Finish can reach.
        guard pulledProgress.contains(book.id) else {
            Task { await retryPullIfDue(for: book) }
            return
        }
        guard position.isFinite, Self.shouldPush(
            next,
            lastPushed: pushedProgress[book.id],
            isPlaying: isPlaying(book.id),
            awaitingPull: false
        ) else { return }

        pushingProgress.insert(book.id)
        let previous = pushedProgress[book.id]
        // Recorded before the request, so a failing server is retried at the next interval
        // rather than on every write.
        pushedProgress[book.id] = next
        let (id, duration, isFinished) = (book.id, book.duration, book.isFinished)
        Task {
            // Sessions first: the server may take their position as the item's, and the
            // progress below, finished or not, has to be the last word.
            await sendSessions(for: book, item: item, server: server, token: token)
            do {
                try await AudiobookShelfAPI.updateProgress(
                    server: server, token: token, item: item,
                    currentTime: position, duration: duration, isFinished: isFinished
                )
            } catch {
                Log.library.error("AudiobookShelf: progress push failed: \(error.localizedDescription)")
                pushingProgress.remove(id)
                // Paused, a finish or a last position has no later write to carry it: forgotten,
                // so the next write or the activation catch-up sends it again. Playing, the next
                // interval's push carries it, so a failing server is not asked every tick.
                if !isPlaying(id), pushedProgress[id] == next {
                    pushedProgress[id] = previous
                }
                return
            }
            pushingProgress.remove(id)
            // A write that came in while this one was in flight was turned away above. Paused,
            // or marked finished, there may be no later write to carry it, so it goes now.
            if !book.isDeleted, book.modelContext != nil { pushProgress(for: book, at: book.latestPosition) }
        }
    }

    /// Takes the server's position before the book opens, when it is the newer one. Bounded by
    /// a short timeout: an unreachable server must not hold up playback of a downloaded book.
    /// Pushes wait until a pull succeeds, so a failed one keeps them waiting for the next.
    /// False when the server gave no answer at all, not even an error.
    @discardableResult
    func pullProgress(for book: AudiobookModel) async -> Bool {
        guard Self.syncsListening, let item = itemID(for: book),
              let (server, token) = session(forItem: item) else { return true }
        pulledProgress.remove(book.id)
        let asked = (position: book.currentPosition, updatedAt: book.positionUpdatedAt)
        pullingProgress.insert(book.id)
        pullAttempts[book.id] = Date()
        defer { pullingProgress.remove(book.id) }
        let remote: AudiobookShelfAPI.MediaProgress?
        do {
            remote = try await AudiobookShelfAPI.progress(server: server, token: token, item: item, timeout: 4)
        } catch {
            Log.library.error("AudiobookShelf: progress pull failed: \(error.localizedDescription)")
            return !(error is URLError)
        }
        pulledProgress.insert(book.id)
        // Playing on from the old position for the seconds this took does not make it the newer
        // one, or opening a book here would undo what was heard elsewhere.
        if let remote, book.positionUpdatedAt != asked.updatedAt,
           abs(book.currentPosition - asked.position) < Self.pullGrace,
           ListenerState.isNewer(remote.updatedAt, than: asked.updatedAt) {
            book.positionUpdatedAt = asked.updatedAt
        }
        // Asked again while it plays: the library's position can be ten minutes old, the player's is not.
        let isPlayerAhead = book.latestPosition != book.currentPosition
            && !GlobalAudioManager.shared.awaitsServerPosition
        guard let remote, !isPlayerAhead,
              ListenerState.shared.apply(.position(remote.currentTime), to: book, from: .server, at: remote.updatedAt)
        else {
            // Ours is the newer one, and a write turned away while the pull was out may have been the last.
            pushProgress(for: book, at: book.latestPosition)
            return true
        }
        // ListenerState does not push a server change back to the server; this is what the
        // server holds now, so the next local write is throttled against it.
        pushedProgress[book.id] = PushedProgress(position: remote.currentTime, isFinished: remote.isFinished)
        if remote.isFinished != book.isFinished {
            ListenerState.shared.apply(remote.isFinished ? .finish : .unfinish, to: book, from: .server, at: remote.updatedAt)
        }
        return true
    }

    /// Pulls for a book whose last pull failed or that had none yet, so an offline moment does
    /// not hold its pushes back until the next launch. At most every `pullRetryInterval`, never two at once.
    /// False when it asked and the server gave no answer.
    @discardableResult
    func retryPullIfDue(for book: AudiobookModel) async -> Bool {
        guard !pulledProgress.contains(book.id), !pullingProgress.contains(book.id),
              Self.isPullRetryDue(lastAttempt: pullAttempts[book.id], now: Date()) else { return true }
        return await pullProgress(for: book)
    }
}
