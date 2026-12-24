import Foundation
import LibraryModels
import Testing
@testable import Isora

/// What a launch that ended in a crash left on this device, handed to the library by the next.
@MainActor
struct PlaybackCheckpointTests {
    private let controller = SwiftDataController.inMemory()
    private let statistics: ReadingStatistics
    private let state: ListenerState
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/checkpoint.json")
    private let date = Date(timeIntervalSince1970: 1_000_000)

    init() {
        statistics = ReadingStatistics(store: controller)
        state = ListenerState(store: controller, statistics: statistics, outbound: [])
    }

    private func book(savedAt: TimeInterval) -> AudiobookModel {
        let book = AudiobookModel(title: "Dune", duration: 3600)
        book.currentPosition = 100
        book.positionUpdatedAt = date.addingTimeInterval(savedAt)
        controller.context.insert(book)
        return book
    }

    private func leaveCheckpoint(of id: UUID, at position: TimeInterval, played: Bool = true) {
        PlaybackCheckpoint(
            audiobookID: id, position: position, hasPlayedToPosition: played,
            listening: 300, listenedFrom: 100, listenedTo: 400, date: date
        ).write(to: file)
    }

    @Test("What the library missed is restored, once")
    func restoresOnce() {
        let book = book(savedAt: -300)
        leaveCheckpoint(of: book.id, at: 400)
        state.restoreCheckpoint(from: file)
        state.restoreCheckpoint(from: file)

        #expect(book.currentPosition == 400)
        #expect(book.positionUpdatedAt == date)
        #expect(book.lastPlayed == date)
        #expect(statistics.sessions.map(\.seconds) == [300])
        #expect(statistics.sessions.first?.startedAt == date.addingTimeInterval(-300))
        #expect(PlaybackCheckpoint.read(from: file) == nil)
        #expect(controller.context.hasChanges == false)
    }

    @Test("A newer position from another device stays, and what was heard here still counts")
    func newerPositionWins() {
        let book = book(savedAt: 60)
        leaveCheckpoint(of: book.id, at: 400)
        state.restoreCheckpoint(from: file)

        #expect(book.currentPosition == 100)
        #expect(statistics.sessions.map(\.seconds) == [300])
        #expect(controller.context.hasChanges == false)
    }

    @Test("The last seconds are a Finish when they were played to, not when they were seeked to", arguments: [true, false])
    func finishesOnlyWhenPlayed(played: Bool) {
        let book = book(savedAt: -300)
        leaveCheckpoint(of: book.id, at: 3590, played: played)
        state.restoreCheckpoint(from: file)

        #expect(book.currentPosition == 3590)
        #expect(book.isFinished == played)
    }

    @Test("A checkpoint of an audiobook deleted since is dropped")
    func deletedAudiobook() {
        leaveCheckpoint(of: UUID(), at: 400)
        state.restoreCheckpoint(from: file)

        #expect(statistics.sessions.isEmpty)
        #expect(PlaybackCheckpoint.read(from: file) == nil)
    }

    @Test("Listening logged ten minutes at a time is one session, until a pause")
    func longStretchesAreOneSession() {
        let book = book(savedAt: 0)
        statistics.addListeningTime(600, for: book, at: date)
        statistics.addListeningTime(600, for: book, at: date.addingTimeInterval(600))
        #expect(statistics.sessions.map(\.seconds) == [1200])

        // Paused for three minutes, then ten more.
        statistics.addListeningTime(600, for: book, at: date.addingTimeInterval(1380))
        #expect(statistics.sessions.map(\.seconds) == [1200, 600])
    }
}
