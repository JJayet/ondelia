import AudiobookShelfClient
import Foundation
import LibraryModels
import Testing
@testable import Isora

/// What follows an audiobook that ended under the listener's eyes.
@MainActor
@Suite("The end of an audiobook", .serialized)
struct BookFinishTests {
    private let manager = GlobalAudioManager.shared
    private let service = AudiobookShelfService.shared
    private let finished = createTestAudiobook(isMultiFile: false, title: "Tides")
    private let next = createTestAudiobook(isMultiFile: false, title: "Ebb")

    init() {
        manager.unload()
        service.problem = nil
    }

    private func item() throws -> LibraryEntry {
        // On no server that is signed in.
        .server(try JSONDecoder().decode(AudiobookShelfAPI.Item.self, from: Data("""
            {"id": "\(UUID().uuidString)", "media": {"duration": 60, "metadata": {"title": "Flood", "authorName": "Ann Lee"}}}
            """.utf8)))
    }

    @Test("The player closed on it, the next one starts, unless a sleep timer ended there")
    func leaving() {
        defer { manager.unload() }
        manager.bookFinish = BookFinish(book: finished, next: .book(next), startsNext: false)
        manager.leaveFinish()
        #expect(manager.bookFinish == nil)
        #expect(manager.currentAudiobook == nil)

        manager.bookFinish = BookFinish(book: finished, next: .book(next), startsNext: true)
        manager.leaveFinish()
        #expect(manager.bookFinish == nil)
        #expect(manager.currentAudiobook?.id == next.id)
    }

    @Test("Play pressed on headphones starts the next one, and leaves the finished one finished")
    func playingFromHeadphones() async throws {
        defer { manager.unload() }
        let ended = try await loadFixtureBook(into: manager)
        ended.isFinished = true
        manager.bookFinish = BookFinish(book: ended, next: .book(next), startsNext: true)
        manager.remotePlay()
        #expect(manager.currentAudiobook?.id == next.id)
        #expect(manager.bookFinish == nil)
        #expect(ended.isFinished)
    }

    @Test("Reset while it plays, an audiobook stops at its start, and the next save keeps it there")
    func resettingWhilePlaying() async throws {
        defer { manager.unload() }
        let book = try await loadFixtureBook(into: manager)
        manager.seek(to: 1)
        manager.resumePlayback()
        try #require(await waitUntil { manager.isPlaying() })
        manager.resetProgress(of: book)
        #expect(!manager.isPlaying())
        #expect(book.currentPosition == 0)
        #expect(await waitUntil { manager.getCurrentTime() == 0 })
        #expect(!book.hasCurrentChapter)
        #expect(manager.undoSeekOrigin == nil)
        manager.persistProgress()
        #expect(book.currentPosition == 0)
    }

    @Test("With nothing to follow, play starts the finished one over")
    func playingAgain() async throws {
        defer { manager.unload() }
        let ended = try await loadFixtureBook(into: manager)
        ended.isFinished = true
        manager.bookFinish = BookFinish(book: ended, next: nil, startsNext: true)
        manager.remotePlay()
        #expect(manager.currentAudiobook?.id == ended.id)
        #expect(manager.bookFinish == nil)
        #expect(!ended.isFinished)
    }

    @Test("Put off, nothing starts when the player closes")
    func puttingOff() {
        defer { manager.unload() }
        manager.bookFinish = BookFinish(book: finished, next: .book(next), startsNext: true)
        manager.dropNext()
        manager.leaveFinish()
        #expect(manager.currentAudiobook == nil)
    }

    @Test("A server's audiobook that cannot be had is told, and can be asked for again")
    func failing() async throws {
        defer { service.problem = nil }
        var failures = 0
        for count in 1...2 {
            manager.play(try item()) { failures += 1 }
            #expect(await waitUntil { failures == count })
            #expect(manager.joining == nil)
        }
        #expect(service.problem != nil)
    }

    @Test("Given up on its way, a server's audiobook neither plays nor complains")
    func givingUp() async throws {
        var hasFailed = false
        manager.play(try item()) { hasFailed = true }
        let joining = try #require(manager.joining)
        manager.dropNext()
        await joining.value
        #expect(!hasFailed)
        #expect(service.problem == nil)
        #expect(manager.currentAudiobook == nil)
    }
}
