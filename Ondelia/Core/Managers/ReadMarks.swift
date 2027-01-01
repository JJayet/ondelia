import Foundation
import LibraryModels

/// What the listener last marked as read or unread by hand, and how it was before. Marking moves the position to
/// the end, or back to the start: without this, one swipe too many lost the place in the audiobook.
@MainActor
@Observable
final class ReadMarks {
    static let shared = ReadMarks(state: .shared, queue: .shared)

    /// Audiobooks marked in one go.
    struct Mark: Identifiable {
        let id = UUID()
        let isFinished: Bool
        fileprivate let before: [Before]

        /// What was done, for the listener.
        var label: String {
            let count = before.count
            if count > 1 {
                let several = isFinished
                    ? NSLocalizedString("%d audiobooks marked as read", comment: "After marking several, beside Undo")
                    : NSLocalizedString("%d audiobooks marked as unread", comment: "After marking several, beside Undo")
                return String(format: several, count)
            }
            return String(
                format: isFinished
                    ? NSLocalizedString("%@ is marked as read", comment: "After marking an audiobook, beside Undo")
                    : NSLocalizedString("%@ is marked as unread", comment: "After marking an audiobook, beside Undo"),
                before.first?.audiobook.title ?? AudiobookModel.unknownTitle
            )
        }
    }

    fileprivate struct Before {
        let audiobook: AudiobookModel
        let position: TimeInterval
        let lastPlayed: Date
        /// When it was finished, for one marked as unread: the same month gets it back. Nil when the statistics
        /// have no such date, as after a reset.
        let finishedAt: Date?
        /// A finish takes it out of Up Next.
        let place: PlayQueue.Place
    }

    private(set) var last: Mark?
    private let state: ListenerState
    private let queue: PlayQueue
    /// Where the listener is: a playing audiobook is minutes ahead of what the library has saved.
    private let position: (AudiobookModel) -> TimeInterval

    init(state: ListenerState, queue: PlayQueue, position: ((AudiobookModel) -> TimeInterval)? = nil) {
        self.state = state
        self.queue = queue
        self.position = position ?? { $0.latestPosition }
    }

    /// Marks those that are not so already.
    func mark(_ audiobooks: [AudiobookModel], finished: Bool) {
        let before = audiobooks.filter { $0.isFinished != finished }.map { audiobook in
            Before(
                audiobook: audiobook,
                position: position(audiobook),
                lastPlayed: audiobook.lastPlayed,
                finishedAt: finished ? nil : finish(of: audiobook),
                place: queue.place(of: audiobook)
            )
        }
        guard !before.isEmpty else { return }
        for entry in before { state.apply(finished ? .finish : .unfinish, to: entry.audiobook, from: .listener) }
        last = Mark(isFinished: finished, before: before)
    }

    func toggle(_ audiobook: AudiobookModel) { mark([audiobook], finished: !audiobook.isFinished) }

    /// Puts everything back. An audiobook deleted since, or marked the other way, is left alone; one listened to
    /// since keeps its new place.
    func undo() {
        guard let mark = last else { return }
        last = nil
        // In the order they wait, so that each finds its place again.
        for entry in mark.before.sorted(by: { ($0.place.index ?? .max) < ($1.place.index ?? .max) }) {
            let audiobook = entry.audiobook
            guard audiobook.modelContext != nil, audiobook.isFinished == mark.isFinished else { continue }
            let (now, lastPlayed) = (position(audiobook), audiobook.lastPlayed)
            let hasMoved = now != (mark.isFinished ? audiobook.duration : 0) || lastPlayed != entry.lastPlayed
            state.apply(mark.isFinished ? .unfinish : .finish, to: audiobook, from: .listener, at: entry.finishedAt)
            if !mark.isFinished, entry.finishedAt == nil { state.statistics.retractFinish(audiobook) }
            state.apply(.seek(hasMoved ? now : entry.position), to: audiobook, from: .listener)
            audiobook.lastPlayed = lastPlayed
            queue.putBack(audiobook, removedFrom: entry.place)
        }
        state.store.save()
    }

    func forget() { last = nil }

    private func finish(of audiobook: AudiobookModel) -> Date? {
        state.statistics.sessions.filter { $0.finishedBook && $0.bookID == audiobook.id }.map(\.startedAt).max()
    }
}
