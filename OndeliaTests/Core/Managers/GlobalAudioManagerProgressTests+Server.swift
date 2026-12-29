import AudiobookShelfClient
import Foundation
import LibraryModels
import Testing
@testable import Isora

/// What the audiobook's server hears between two writes to the library.
extension GlobalAudioManagerProgressTests {
    /// Runs `body` with `book` linked to `stub`, saved to the library a moment ago and half a second in.
    private func streaming(_ book: AudiobookModel, from stub: StubServer, _ body: (AudiobookShelfService) async throws -> Void) async throws {
        let (service, context) = (AudiobookShelfService.shared, SwiftDataController.shared.context)
        let account = AudiobookShelfAccount(server: stub.url, username: "reader")
        let link = AudiobookShelfLinkModel(audiobookID: book.id, itemID: "li_tick")
        context.insert(link)
        service.linksDidChange()
        service.accounts = [account]
        service.tokens = [account.id: "token"]
        defer {
            manager.unload()
            context.delete(link)
            SwiftDataController.shared.save()
            service.linksDidChange()
            service.reload()
        }
        manager.lastProgressSave = Date()
        manager.savedChapter = nil
        try #require(manager.player).seek(to: 0.5)
        try await stub.run { try await body(service) }
    }

    @Test("Between two library saves, the server hears where a playing book is")
    func serverHearsBetweenSaves() async throws {
        let book = try await playingBook()
        let stub = StubServer { _ in .init(status: 200) }
        try await streaming(book, from: stub) { service in
            service.pulledProgress.insert(book.id)
            manager.progressTick()
            #expect(await waitUntil { !service.pushingProgress.contains(book.id) })
            // The library still waits: every write there is an iCloud upload.
            #expect(book.currentPosition == 0)
            #expect(stub.paths == ["/api/me/progress/li_tick"])
            #expect(service.pushedProgress[book.id]?.position == 0.5)
        }
    }

    @Test("A server that answers late does not move a book that has played on since the last save")
    func lateAnswerLosesToPlayer() async throws {
        let book = try await playingBook()
        book.positionUpdatedAt = Date(timeIntervalSinceNow: -540)
        let minuteAgo = Int(Date(timeIntervalSinceNow: -60).timeIntervalSince1970 * 1000)
        let stub = StubServer { _ in
            .init(body: #"{"currentTime": 1000, "duration": 3600, "isFinished": false, "lastUpdate": \#(minuteAgo)}"#)
        }
        try await streaming(book, from: stub) { service in
            manager.progressTick()
            #expect(await waitUntil { service.pushedProgress[book.id] != nil && !service.pushingProgress.contains(book.id) })
            #expect(book.currentPosition == 0)
            #expect(service.pushedProgress[book.id]?.position == 0.5)
            #expect(stub.requests.map(\.httpMethod) == ["GET", "PATCH"])
        }
    }
}
