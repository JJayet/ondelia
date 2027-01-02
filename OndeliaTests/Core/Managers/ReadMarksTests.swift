import Foundation
import LibraryModels
import SwiftData
import Testing
@testable import Isora

/// Marked as read or unread by hand, and taken back.
@MainActor
struct ReadMarksTests {
    private let controller = SwiftDataController.inMemory()
    private let statistics: ReadingStatistics
    private let state: ListenerState
    private let queue: PlayQueue
    private let marks: ReadMarks
    private let yesterday = Date(timeIntervalSince1970: 1_000_000)

    init() throws {
        let suite = "ReadMarksTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let queue = PlayQueue(defaults: defaults)
        statistics = ReadingStatistics(store: controller)
        // As in the app, where a Finish takes the audiobook out of Up Next.
        let upNext = ListenerState.Outbound(source: nil) { accepted in
            if accepted.finishedChanged, accepted.audiobook.isFinished { queue.remove(accepted.audiobook) }
        }
        state = ListenerState(store: controller, statistics: statistics, outbound: [upNext])
        self.queue = queue
        marks = ReadMarks(state: state, queue: queue)
    }

    private func book(_ title: String, at position: TimeInterval = 0) -> AudiobookModel {
        let book = AudiobookModel(title: title, duration: 3600)
        controller.context.insert(book)
        book.currentPosition = position
        book.lastPlayed = yesterday
        return book
    }

    private var finishes: [Date] { statistics.sessions.filter(\.finishedBook).map(\.startedAt) }

    @Test("Undo gives back the place a mark as read took away")
    func undoesRead() {
        let dune = book("Dune", at: 1200)
        marks.toggle(dune)
        #expect(dune.isFinished)
        #expect(dune.currentPosition == 3600)

        marks.undo()
        #expect(!dune.isFinished)
        #expect(dune.currentPosition == 1200)
        #expect(dune.lastPlayed == yesterday)
        #expect(finishes.isEmpty)
        #expect(marks.last == nil)
    }

    @Test("Undo gives back a finish with its date, so that its month keeps it")
    func undoesUnread() {
        let dune = book("Dune", at: 3100)
        state.apply(.finish, to: dune, from: .player, at: yesterday)
        marks.toggle(dune)
        #expect(!dune.isFinished)
        #expect(dune.currentPosition == 0)
        #expect(finishes.isEmpty)

        marks.undo()
        #expect(dune.isFinished)
        #expect(dune.currentPosition == 3100)
        #expect(finishes == [yesterday])
    }

    @Test("A finish given back keeps its date, whatever was listened to since")
    func undoesUnreadAfterListening() {
        let dune = book("Dune")
        state.apply(.finish, to: dune, from: .player, at: yesterday)
        marks.toggle(dune)
        statistics.addListeningTime(60, for: dune)

        marks.undo()
        #expect(dune.isFinished)
        #expect(finishes == [yesterday])
        #expect(statistics.sessions.map(\.seconds).reduce(0, +) == 60)
    }

    @Test("Several come back to their places in Up Next, and those already read are left alone")
    func undoesSeveral() {
        let (first, second, third) = (book("First", at: 10), book("Second", at: 20), book("Third"))
        let done = book("Done", at: 50)
        done.isFinished = true
        for book in [first, second, third] { queue.append(book) }

        marks.mark([third, first, done], finished: true)
        #expect(queue.bookIDs == [second.id])
        #expect(done.currentPosition == 50)

        marks.undo()
        #expect(queue.bookIDs == [first.id, second.id, third.id])
        #expect([first, second, third].map(\.currentPosition) == [10, 20, 0])
        #expect(done.isFinished)
    }

    @Test("An audiobook marked the other way since is left as the listener wants it")
    func leavesLaterChanges() {
        let dune = book("Dune", at: 1200)
        marks.toggle(dune)
        state.apply(.unfinish, to: dune, from: .listener)
        marks.undo()
        #expect(!dune.isFinished)
        #expect(dune.currentPosition == 0)
    }

    @Test("A place reached since the mark is kept")
    func keepsLaterPlace() {
        let dune = book("Dune", at: 3100)
        state.apply(.finish, to: dune, from: .player, at: yesterday)
        marks.toggle(dune)
        state.apply(.position(400), to: dune, from: .player)
        let played = dune.lastPlayed
        marks.undo()
        #expect(dune.isFinished)
        #expect(dune.currentPosition == 400)
        #expect(dune.lastPlayed == played)
    }

    @Test("A playing audiobook gets back where the listener was, not what was last saved")
    func usesLivePosition() {
        var live: TimeInterval = 1500
        let marks = ReadMarks(state: state, queue: queue) { $0.isFinished ? $0.currentPosition : live }
        let dune = book("Dune", at: 1200)
        marks.toggle(dune)
        live = 0
        marks.undo()
        #expect(dune.currentPosition == 1500)
    }

    @Test("A finish the statistics no longer had is not made up by Undo")
    func inventsNoFinish() {
        let dune = book("Dune", at: 3600)
        dune.isFinished = true
        marks.toggle(dune)
        marks.undo()
        #expect(dune.isFinished)
        #expect(finishes.isEmpty)
    }

    @Test("Nothing to mark leaves the last mark alone")
    func marksNothing() {
        let dune = book("Dune", at: 1200)
        marks.toggle(dune)
        let last = marks.last?.id
        marks.mark([dune], finished: true)
        #expect(marks.last?.id == last)
    }
}
