import Foundation
import LibraryModels
import Testing
@testable import Isora

/// The playback position reaching the library: on the save timer while a book plays, and on
/// what the listener does. In between it is written to this device only (`PlaybackCheckpoint`).
@MainActor
@Suite("GlobalAudioManager progress saving", .serialized)
struct GlobalAudioManagerProgressTests {
    let manager = GlobalAudioManager.shared

    /// The fixture, playing, half way through. Put there, not waited for: the CI simulator has no
    /// audio output and playback on it stalls at random, and these tests are about what is written.
    func playingBook() async throws -> AudiobookModel {
        await AudiobookManager.shared.swiftDataController.whenLoaded()
        let book = try await loadFixtureBook(into: manager)
        manager.resumePlayback()
        let isPlaying = await waitUntil { manager.isPlaying() }
        try #require(isPlaying)
        // On the player itself: the manager would write the position as it seeks.
        try #require(manager.player).seek(to: 1.3)
        return book
    }

    @Test("A playing book writes its position on the save timer")
    func saveTimerWritesPosition() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        #expect(book.currentPosition == 0)

        let timer = try #require(manager.progressTimer)
        #expect(timer.timeInterval == 5)
        timer.fire()

        #expect(await waitUntil { book.currentPosition > 0.4 })
        // Still playing: this is the timer's write, not the one pausing makes.
        #expect(manager.playbackState == .playing)
    }

    @Test("Left alone, a playing book is saved every ten minutes; at an event, once a minute at most")
    func savesAreSpacedOut() {
        let now = Date()
        func isDue(_ seconds: TimeInterval, atEvent: Bool = false) -> Bool {
            GlobalAudioManager.isProgressSaveDue(lastSave: now.addingTimeInterval(-seconds), atEvent: atEvent, now: now)
        }
        #expect(GlobalAudioManager.isProgressSaveDue(lastSave: .distantPast, now: now))
        #expect(!isDue(60))
        #expect(!isDue(595))
        // The last tick of the ten minutes, a moment early.
        #expect(isDue(599.99))
        #expect(!isDue(55, atEvent: true))
        #expect(isDue(59.99, atEvent: true))
    }

    @Test("Ticks between two saves write to this device, not to the library")
    func ticksBetweenSavesWriteCheckpoint() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        let player = try #require(manager.player)
        let start = Date()
        manager.lastProgressSave = .distantPast

        player.seek(to: 1)
        manager.progressTick(now: start)
        #expect(book.currentPosition == 1)
        #expect(PlaybackCheckpoint.read() == nil)
        #expect(book.latestPosition == 1)

        player.seek(to: 0.5)
        manager.progressTick(now: start.addingTimeInterval(5))
        #expect(book.currentPosition == 1)
        // What the library shows meanwhile, of this audiobook and no other.
        #expect(book.latestPosition == 0.5)
        #expect(AudiobookModel(title: "Another", duration: 3600).latestPosition == 0)
        #expect(PlaybackCheckpoint.read()?.audiobookID == book.id)
        #expect(PlaybackCheckpoint.read()?.position == 0.5)

        manager.progressTick(now: start.addingTimeInterval(599.99))
        #expect(book.currentPosition == 0.5)
        #expect(PlaybackCheckpoint.read() == nil)
        #expect(manager.unsavedPosition == nil)
    }

    @Test("Playing into another chapter is saved, once a minute has passed")
    func newChapterIsSaved() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        book.chapters = [
            ChapterModel(title: "1", chapterNumber: 1, startTime: 0, endTime: 1),
            ChapterModel(title: "2", chapterNumber: 2, startTime: 1, endTime: 2)
        ]
        let player = try #require(manager.player)
        let start = Date()
        manager.lastProgressSave = .distantPast
        player.seek(to: 0.5)
        manager.progressTick(now: start)

        player.seek(to: 0.6)
        manager.progressTick(now: start.addingTimeInterval(60))
        #expect(book.currentPosition == 0.5)

        player.seek(to: 1.2)
        manager.progressTick(now: start.addingTimeInterval(65))
        #expect(book.currentPosition == 1.2)
    }

    @MainActor
    private final class Count {
        var value = 0
    }

    @Test("A chapter played to its end is told once, though its position is saved up to a minute later")
    func chapterEndsOnce() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        book.chapters = [
            ChapterModel(title: "1", chapterNumber: 1, startTime: 0, endTime: 1),
            ChapterModel(title: "2", chapterNumber: 2, startTime: 1, endTime: 2)
        ]
        // Asked who writes each time a chapter ends.
        let (notes, asked) = (ChapterNotes.shared, Count())
        let mind = notes.mind
        defer { notes.mind = mind }
        notes.mind = {
            asked.value += 1
            return nil
        }
        let player = try #require(manager.player)
        let start = Date()
        manager.lastProgressSave = .distantPast
        player.seek(to: 0.5)
        manager.progressTick(now: start)
        manager.hasPlayedToPosition = true
        asked.value = 0

        player.seek(to: 1.2)
        for seconds in [5.0, 10, 15] { manager.progressTick(now: start.addingTimeInterval(seconds)) }
        #expect(asked.value == 1)
        #expect(book.currentPosition == 0.5)
    }

    @Test("Leaving or opening the app saves a playing book, and not a paused one again")
    func appPhaseSavesOnlyWhilePlaying() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        manager.lastProgressSave = .distantPast
        manager.persistProgressIfPlaying()
        #expect(book.currentPosition > 0)

        manager.pausePlayback()
        let saved = book.positionUpdatedAt
        manager.lastProgressSave = .distantPast
        manager.persistProgressIfPlaying()
        #expect(book.positionUpdatedAt == saved)
    }

    @Test("A skip while playing is written on the next tick")
    func skipIsWrittenOnTheNextTick() async throws {
        let book = try await playingBook()
        defer { manager.unload() }
        let start = Date()
        manager.lastProgressSave = .distantPast
        manager.progressTick(now: start)

        manager.skipBackward(0.5)
        let target = manager.getCurrentTime()
        #expect(book.currentPosition != target)

        manager.progressTick(now: start.addingTimeInterval(5))
        #expect(book.currentPosition == target)
    }

    @Test("Moving a paused book to its last seconds is not a Finish, whatever writes it afterwards")
    func pausedSeekNearEndIsNotFinish() async throws {
        await AudiobookManager.shared.swiftDataController.whenLoaded()
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        // The fixture's own length, so all of it is within `finishThreshold` of the end.
        book.duration = manager.getDuration()

        manager.seek(to: 1)
        #expect(book.currentPosition == 1)
        #expect(!book.isFinished)

        manager.skipForward(0.5)
        #expect(book.currentPosition == 1.5)
        #expect(!book.isFinished)

        // Whatever writes it next.
        manager.persistProgress()
        #expect(!book.isFinished)
    }

    @Test("Playing on from a seek makes the position one that was played to")
    func playingOnFromSeek() async throws {
        _ = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        manager.seek(to: 1)

        // What a seek made while paused reports as it lands.
        manager.countListening(from: 1, to: 1.01)
        #expect(!manager.hasPlayedToPosition)

        manager.playbackState = .playing
        manager.countListening(from: 1, to: 1.25)
        #expect(manager.hasPlayedToPosition)

        manager.playbackState = .paused
        manager.unloggedListening = 0
        manager.unloggedStretch = nil
    }

    @Test("Opening a book leaves its credits alone until it plays")
    func creditsScanWaitsForPlay() async throws {
        _ = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        #expect(manager.awaitsCreditsScan)

        manager.resumePlayback()
        #expect(!manager.awaitsCreditsScan)
    }

    @Test("The save timer runs only while playing")
    func saveTimerStopsOnPause() async throws {
        _ = try await playingBook()
        defer { manager.unload() }
        #expect(manager.progressTimer != nil)

        manager.pausePlayback()

        #expect(manager.progressTimer == nil)
    }

    @Test("A save writes the position the book is at")
    func saveWritesPosition() async throws {
        let book = try await playingBook()
        defer { manager.unload() }

        manager.persistProgress()

        #expect(abs(book.currentPosition - manager.getCurrentTime()) < 0.3)
        #expect(book.currentPosition > 0.4)
        #expect(book.positionUpdatedAt != nil)
    }

    @Test("A book still loading does not overwrite its saved position with zero")
    func loadingBookKeepsSavedPosition() async throws {
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        book.currentPosition = 1.5
        manager.isLoading = true

        manager.persistProgress()

        #expect(book.currentPosition == 1.5)
        manager.isLoading = false
    }

    @Test("Opening another book stops the last one's save timer")
    func loadingAnotherBookStopsSaveTimer() async throws {
        let book = try await playingBook()
        defer {
            manager.unload()
            PlayQueue.shared.remove(book)
        }
        #expect(manager.progressTimer != nil)

        manager.loadAudiobook(AudiobookModel(title: "Next", duration: 3600))

        #expect(manager.progressTimer == nil)
    }

    @Test("The book another one interrupts is first in Up Next, and leaves it when it is opened again")
    func interruptedBookIsUpNext() async throws {
        let book = try await playingBook()
        let next = AudiobookModel(title: "Next", duration: 3600)
        defer {
            manager.unload()
            PlayQueue.shared.remove(book)
        }
        // Playing, it is not in its own Up Next. Its position is still only in the player.
        #expect(!PlayQueue.shared.contains(book))
        #expect(book.currentPosition == 0)
        // The fixture is seconds long: only one that was queued waits again so early.
        PlayQueue.shared.append(book)
        PlayQueue.shared.start(book)

        manager.loadAudiobook(next)
        #expect(PlayQueue.shared.bookIDs.first == book.id)

        manager.loadAudiobook(book)
        #expect(!PlayQueue.shared.contains(book))
        // Never played.
        #expect(!PlayQueue.shared.contains(next))
    }

    @Test("A book opened with none before it leaves Up Next, except at launch, when it opens by itself")
    func firstBookLeavesUpNext() {
        let book = AudiobookModel(title: "Next", duration: 3600)
        manager.unload()
        defer {
            manager.unload()
            PlayQueue.shared.remove(book)
        }
        PlayQueue.shared.append(book)

        manager.loadAudiobook(book, activatesSession: false)
        #expect(PlayQueue.shared.contains(book))

        manager.unload()
        manager.loadAudiobook(book)
        #expect(!PlayQueue.shared.contains(book))
    }

    @Test("The audiobook that opened by itself at launch is not next after itself, and leaves Up Next once it plays")
    func openedAtLaunchLeavesUpNext() async throws {
        let book = try fixtureBook("Fixture")
        let library = AudiobookManager.shared
        manager.unload()
        library.audiobooks.append(book)
        PlayQueue.shared.prepend(book)
        defer {
            manager.unload()
            PlayQueue.shared.remove(book)
            library.audiobooks.removeAll { $0.id == book.id }
        }

        manager.loadAudiobook(book, activatesSession: false)
        try #require(await waitUntil(timeout: 5) { manager.isReady && manager.player != nil })
        #expect(PlayQueue.shared.contains(book))
        #expect(library.upNextEntry(after: book)?.book?.id != book.id)

        manager.resumePlayback()
        #expect(await waitUntil { !PlayQueue.shared.contains(book) })
    }

    @Test("The end of an audiobook starts the next one, not itself, when Up Next still holds it")
    func endGoesPastItself() async throws {
        let book = try await loadFixtureBook(into: manager)
        // Already finished, so the end logs no Finish and leaves the library as it is.
        book.isFinished = true
        let next = try fixtureBook("Queued")
        let library = AudiobookManager.shared
        library.audiobooks += [book, next]
        PlayQueue.shared.prepend(next)
        PlayQueue.shared.prepend(book)
        defer {
            manager.unload()
            for book in [book, next] { PlayQueue.shared.remove(book) }
            library.audiobooks.removeAll { [book.id, next.id].contains($0.id) }
        }

        manager.player?.onPlaybackEnded?()

        #expect(manager.currentAudiobook?.id == next.id)
    }

    @Test("A collection played in a row starts with the first that can play, or goes on with the one under way")
    func playsInARow() async throws {
        let missing = AudiobookModel(title: "Missing", duration: 3600)
        let (first, second, third) = (try fixtureBook("First"), try fixtureBook("Second"), try fixtureBook("Third"))
        let (library, queue, saga) = (AudiobookManager.shared, PlayQueue.shared, UUID())
        let books = [missing, first, second, third]
        manager.unload()
        defer {
            manager.unload()
            queue.remove(books, of: saga)
        }

        let played = await library.playInARow(books.map(LibraryEntry.book), of: saga, named: "Saga", books: books)
        #expect(played?.id == first.id)
        #expect(manager.currentAudiobook?.id == first.id)
        #expect(Array(queue.bookIDs.prefix(2)) == [second.id, third.id])

        // In the player already, the second is not left for the first.
        manager.loadAudiobook(second)
        let goesOn = await library.playInARow([first, third].map(LibraryEntry.book), of: saga, named: "Saga", books: books)
        #expect(goesOn?.id == second.id)
        #expect(manager.currentAudiobook?.id == second.id)
        #expect(Array(queue.bookIDs.prefix(2)) == [first.id, third.id])
    }

    @Test("Playing a finished book again starts it from the beginning")
    func finishedBookReplaysFromStart() async throws {
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        book.isFinished = true
        manager.player?.seek(to: manager.getDuration() - 0.5)

        manager.resumePlayback()

        #expect(manager.getCurrentTime() < 0.5)
        #expect(!book.isFinished)
    }

    @Test("Listening again starts over, wherever the finished book stands")
    func playFromStartStartsOver() async throws {
        await AudiobookManager.shared.swiftDataController.whenLoaded()
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        book.isFinished = true
        book.currentPosition = 1
        manager.player?.seek(to: 1)

        manager.playFromStart(book)
        #expect(manager.getCurrentTime() < 0.5)
        #expect(book.currentPosition == 0)
        #expect(!book.isFinished)

        // Its audio failed: it is opened again, at the start too.
        manager.playbackState = .failed
        manager.playFromStart(book)
        #expect(manager.pendingSeek == 0)
        #expect(manager.pendingAutoplay)

        // Not loaded yet: the load goes to the start instead of the saved position.
        manager.playFromStart(AudiobookModel(title: "Next", duration: 3600, currentPosition: 1200, isFinished: true))
        #expect(manager.pendingSeek == 0)
        #expect(manager.pendingAutoplay)
    }

    @Test("An end-of-chapter sleep timer reaching the end of the book stops there, queue or not")
    func endOfChapterSleepStopsAtBookEnd() async throws {
        let book = try await loadFixtureBook(into: manager)
        // Already finished, so the end logs no Finish and leaves the library as it is.
        book.isFinished = true
        let next = AudiobookModel(title: "Queued", duration: 3600)
        let library = AudiobookManager.shared
        library.audiobooks.append(next)
        PlayQueue.shared.append(next)
        defer {
            PlayQueue.shared.remove(next)
            library.audiobooks.removeAll { $0.id == next.id }
            manager.unload()
        }
        manager.sleepChapterEnd = manager.getDuration()

        manager.player?.onPlaybackEnded?()

        #expect(manager.sleepChapterEnd == nil)
        #expect(manager.currentAudiobook?.id == book.id)
        #expect(PlayQueue.shared.contains(next))
    }

    @Test("Listening is measured by how far playback got, at the listener's speed")
    func listeningFollowsPlayback() {
        #expect(GlobalAudioManager.listened(from: 10, to: 10.5, rate: 1) == 0.5)
        #expect(GlobalAudioManager.listened(from: 10, to: 10.5, rate: 2) == 0.25)
        // A stalled stream, a seek either way, and a rate that makes no sense.
        #expect(GlobalAudioManager.listened(from: 10, to: 10, rate: 1) == 0)
        #expect(GlobalAudioManager.listened(from: 10, to: 300, rate: 1) == 0)
        #expect(GlobalAudioManager.listened(from: 300, to: 10, rate: 1) == 0)
        #expect(GlobalAudioManager.listened(from: 10, to: 11, rate: 0) == 0)
    }

    @Test("What was heard reaches the log once")
    func listeningIsLoggedOnce() async throws {
        let store = SwiftDataController.inMemory()
        let statistics = ReadingStatistics(store: store)
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        manager.unloggedListening = 0
        manager.unloggedStretch = nil

        manager.countListening(from: 1, to: 1.5)
        manager.countListening(from: 1.5, to: 2)
        manager.logListening(into: statistics)
        manager.logListening(into: statistics)

        #expect(statistics.sessions.map(\.seconds) == [1])
        #expect(statistics.sessions.first?.bookID == book.id)
        #expect(statistics.sessions.first?.startPosition == 1)
        #expect(statistics.sessions.first?.endPosition == 2)

        // Still the same sitting: it began where it began, and ends where playback now is.
        manager.countListening(from: 40, to: 40.5)
        manager.logListening(into: statistics)

        #expect(statistics.sessions.count == 1)
        #expect(statistics.sessions.first?.startPosition == 1)
        #expect(statistics.sessions.first?.endPosition == 40.5)
    }

    @Test("Play after a failure opens the book again")
    func playRetriesAfterFailure() async throws {
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        let failed = try #require(manager.player)
        manager.playbackState = .failed

        manager.resumePlayback()

        #expect(manager.currentAudiobook === book)
        #expect(await waitUntil(timeout: 5) { manager.playbackState == .playing })
        #expect(manager.player !== failed)
    }

    @Test("A stream that keeps failing stops trying by itself")
    func recoveryIsLimited() {
        let now = Date()
        #expect(GlobalAudioManager.mayRecover(lastRecovery: nil, now: now))
        #expect(!GlobalAudioManager.mayRecover(lastRecovery: now.addingTimeInterval(-10), now: now))
        #expect(GlobalAudioManager.mayRecover(lastRecovery: now.addingTimeInterval(-600), now: now))
    }

    @Test("A server position that comes just after opening moves the player, even while it plays")
    func lateServerPosition() async throws {
        let book = try await loadFixtureBook(into: manager)
        defer { manager.unload() }
        manager.resumePlayback()
        let accepted = ListenerState.Accepted(
            change: .position(1.8), audiobook: book, source: .server, finishedChanged: false
        )
        book.currentPosition = 1.8

        ListenerState.Outbound.player.notify(accepted)
        #expect(manager.getCurrentTime() < 1.5)

        manager.openedBeforePull = 0
        ListenerState.Outbound.player.notify(accepted)
        #expect(manager.getCurrentTime() >= 1.7)
    }
}
