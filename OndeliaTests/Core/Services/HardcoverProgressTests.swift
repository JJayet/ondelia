//
//  HardcoverProgressTests.swift
//  IsoraTests
//

import LibraryModels
import Testing
import Foundation
import SwiftData
@testable import Isora

@Suite("Hardcover progress")
struct HardcoverProgressTests {
    private func edition(_ id: Int, _ seconds: Int) -> HardcoverAPI.AudioEdition {
        HardcoverAPI.AudioEdition(id: id, audioSeconds: seconds)
    }

    @Test("Picks the edition whose length matches the file")
    func picksClosest() {
        let editions = [edition(1, 3600), edition(2, 43_200), edition(3, 21_600)]
        // A twelve-hour book: the abridged and the popular short edition are both wrong.
        #expect(HardcoverAPI.closestEdition(editions, to: 43_100)?.id == 2)
    }

    @Test("Falls back to the most popular edition with no duration to compare")
    func fallsBackToFirst() {
        // Editions arrive most-listened first.
        let editions = [edition(9, 3600), edition(4, 43_200)]
        #expect(HardcoverAPI.closestEdition(editions, to: 0)?.id == 9)
    }

    @Test("Editions with no length are not candidates")
    func skipsLengthless() {
        #expect(HardcoverAPI.closestEdition([edition(1, 0)], to: 3600) == nil)
        #expect(HardcoverAPI.closestEdition([], to: 3600) == nil)
    }

    @Test("Reads where a book already sits on the shelves")
    func shelvedBook() throws {
        func decode(_ json: String) throws -> HardcoverAPI.ShelvedBook? {
            try JSONDecoder().decode(HardcoverAPI.ShelvedBookResponse.self, from: Data(json.utf8)).me.first?.userBooks.first
        }
        let read = try decode(#"{"me":[{"user_books":[{"id":7,"status_id":3}]}]}"#)
        #expect(read?.id == 7)
        #expect(read?.status == .read)
        // Given up: shelved, but not a status the app has.
        #expect(try decode(#"{"me":[{"user_books":[{"id":8,"status_id":5}]}]}"#)?.status == .wantToRead)
        #expect(try decode(#"{"me":[{"user_books":[]}]}"#) == nil)
    }

    @Test("Waits as long as Hardcover asks, within a minute")
    func rateLimitDelay() {
        #expect(HardcoverAPI.retryDelay(header: "12", attempt: 1) == 12)
        #expect(HardcoverAPI.retryDelay(header: "3600", attempt: 1) == 60)
        #expect(HardcoverAPI.retryDelay(header: nil, attempt: 2) == 20)
        #expect(HardcoverAPI.retryDelay(header: "soon", attempt: 1) == 10)
    }

    @Test("A status that failed to go through waits before it is sent again")
    func statusRetry() {
        let now = Date()
        #expect(HardcoverService.mayPushStatus(lastFailure: nil, now: now))
        #expect(!HardcoverService.mayPushStatus(lastFailure: now.addingTimeInterval(-5), now: now))
        #expect(HardcoverService.mayPushStatus(lastFailure: now.addingTimeInterval(-90), now: now))
    }

    @Test("Dates are sent as plain calendar days")
    func dateStamp() {
        let date = Date(timeIntervalSince1970: 1_757_000_000)
        let stamp = HardcoverAPI.dateStamp(date)
        #expect(stamp.count == 10)
        #expect(stamp.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil)
    }

    @Test("A Finish closes the open read once; listening again opens the next one")
    func readLifecycle() {
        let push = HardcoverService.readPush
        // First listen: no read yet, finished or not.
        #expect(push(false, nil, false) == .start)
        #expect(push(true, nil, false) == .start)
        // An open read moves, and is closed by the Finish.
        #expect(push(false, 7, false) == .update(readID: 7))
        #expect(push(true, 7, false) == .update(readID: 7))
        // Closed: nothing more while Finished; a re-listen opens a new read.
        #expect(push(true, 7, true) == .none)
        #expect(push(false, 7, true) == .start)
    }

    @Test("A closed read is remembered per audiobook and read, and can be reopened")
    @MainActor
    func closedReads() {
        // Held for the whole test: a context outlived by its container crashes on first fetch.
        let controller = SwiftDataController.inMemory()
        let context = controller.context
        let book = UUID(), other = UUID()
        HardcoverService.setClosed(true, readID: 7, of: book, in: context)
        HardcoverService.setClosed(true, readID: 7, of: book, in: context)
        #expect(HardcoverService.isClosed(readID: 7, of: book, in: context))
        #expect(!HardcoverService.isClosed(readID: 8, of: book, in: context))
        #expect(!HardcoverService.isClosed(readID: 7, of: other, in: context))
        #expect((try? context.fetchCount(FetchDescriptor<HardcoverClosedReadModel>())) == 1)

        HardcoverService.setClosed(false, readID: 7, of: book, in: context)
        #expect(!HardcoverService.isClosed(readID: 7, of: book, in: context))
        withExtendedLifetime(controller) {}
    }
}
