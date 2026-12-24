import Foundation
import LibraryModels
import SwiftData
import Testing
import WatchSync
@testable import IsoraWatch_Watch_App

/// What the watch must never do is write 0:00 over where the listener was.
@MainActor
@Suite(.serialized)
struct WatchAudioManagerTests {
    private func makeBook(at position: TimeInterval) -> AudiobookModel {
        let book = AudiobookModel(title: "Test", author: "Test", duration: 3600)
        book.currentPosition = position
        WatchLibraryStore.shared.context.insert(book)
        return book
    }

    @Test func aBookStillLoadingKeepsItsPosition() async {
        let audio = WatchAudioManager.shared
        let book = makeBook(at: 500)
        defer { WatchLibraryStore.shared.context.delete(book) }

        let load = Task { await audio.load(book) }
        await Task.yield()
        // What a Crown turn, a skip or a timer did while the server had not answered yet.
        audio.persistProgress()
        audio.skipForward()
        audio.seek(to: 0)
        #expect(book.currentPosition == 500)

        await load.value
        // Nothing to play for this book: it is not left current, and keeps its position.
        #expect(audio.currentBook == nil)
        #expect(!audio.isReady)
        #expect(book.currentPosition == 500)
    }

    @Test func openingAnotherBookWhileOneLoadsLeavesBothPositions() async {
        let audio = WatchAudioManager.shared
        let (first, second) = (makeBook(at: 500), makeBook(at: 900))
        defer { [first, second].forEach(WatchLibraryStore.shared.context.delete) }

        let load = Task { await audio.load(first) }
        await Task.yield()
        await audio.load(second)
        await load.value
        audio.persistProgress()
        #expect(first.currentPosition == 500)
        #expect(second.currentPosition == 900)
    }

    /// A snapshot of `book` as the phone would send it, at the phone's speed.
    private func snapshot(of book: AudiobookModel, speed: Double, sentAt: Date) -> LibrarySnapshot {
        let summary = BookSummary(
            id: book.id, title: "Test", duration: 3600, currentPosition: book.currentPosition, playbackSpeed: speed
        )
        return LibrarySnapshot(books: [summary], sentAt: sentAt)
    }

    @Test func aSpeedChosenHereOutlivesSnapshotsBuiltBeforeThePhoneKnewIt() {
        let sync = PhoneSyncService.shared
        let book = makeBook(at: 0)
        defer {
            sync.pendingSpeeds[book.id] = nil
            WatchLibraryStore.shared.context.delete(book)
        }

        WatchAudioManager.shared.setRate(1.4, for: book)
        #expect(book.speed == 1.4)
        sync.apply(snapshot(of: book, speed: 1, sentAt: Date()))
        #expect(book.speed == 1.4)

        // The phone took it over: from here on its word counts again.
        sync.apply(snapshot(of: book, speed: Double(Float(1.4)), sentAt: Date()))
        #expect(sync.pendingSpeeds[book.id] == nil)
        sync.apply(snapshot(of: book, speed: 2, sentAt: Date()))
        #expect(book.speed == 2)
    }

    @Test func aSpeedThePhoneNeverConfirmedIsGivenUp() {
        let now = Date()
        let pending = PendingSpeed(speed: 1.4, chosenAt: now)
        #expect(pending.holds(against: 1, sentAt: now.addingTimeInterval(5)))
        #expect(!pending.holds(against: 1.4, sentAt: now.addingTimeInterval(5)))
        #expect(!pending.holds(against: 1, sentAt: now.addingTimeInterval(3600)))
    }
}
