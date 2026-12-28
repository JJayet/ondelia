import Foundation
import LibraryModels
import Testing
@testable import Isora

/// The next and previous buttons of a car or headphones.
@MainActor
@Suite("Track buttons", .serialized)
struct TrackButtonsTests {
    private let manager = GlobalAudioManager.shared

    /// Three chapters of ten minutes.
    private func load(from folder: URL, at position: TimeInterval = 0, then seek: TimeInterval? = nil) async throws {
        manager.unload()
        let book = createTestAudiobook(isMultiFile: true, title: "Track buttons")
        book.fileURL = folder.path
        book.currentPosition = position
        book.chapters = (0..<3).map {
            ChapterModel(
                title: "\($0)", chapterNumber: Int16($0 + 1),
                startTime: Double($0) * 600, endTime: Double($0 + 1) * 600
            )
        }
        manager.loadAudiobook(book)
        if let seek { manager.seek(to: seek) }
        try #require(await waitUntil { !manager.isLoading && manager.player?.tracks.count == 3 })
    }

    @Test("They skip by the seconds from Settings")
    func seconds() async throws {
        let folder = createTestChapterFolder(named: "track-buttons-seconds")
        defer {
            manager.unload()
            removeTempItems(folder)
        }
        try await load(from: folder)

        manager.seek(to: 900)
        manager.trackButtonPressed(.next, does: .seconds)
        let ahead = 900 + ThemeManager.shared.skipForwardInterval.seconds
        #expect(manager.getCurrentTime() == ahead)
        manager.trackButtonPressed(.previous, does: .seconds)
        #expect(manager.getCurrentTime() == ahead - ThemeManager.shared.skipBackInterval.seconds)
    }

    @Test("They change chapter when the listener chose that")
    func chapters() async throws {
        let folder = createTestChapterFolder(named: "track-buttons-chapter")
        defer {
            manager.unload()
            removeTempItems(folder)
        }
        try await load(from: folder)

        manager.seek(to: 900)
        manager.trackButtonPressed(.next, does: .chapter)
        #expect(manager.getCurrentTime() == 1_200)
        manager.seek(to: 900)
        manager.trackButtonPressed(.previous, does: .chapter)
        #expect(manager.getCurrentTime() == 600)
    }

    @Test("A chapter chosen on a book that was not loaded can be undone")
    func undoAfterLoading() async throws {
        let folder = createTestChapterFolder(named: "track-buttons-undo")
        defer {
            manager.unload()
            removeTempItems(folder)
        }
        await AudiobookManager.shared.swiftDataController.whenLoaded()
        try await load(from: folder, at: 900, then: 1_200)

        #expect(manager.getCurrentTime() == 1_200)
        // Written at once: the app may be closed before anything plays.
        #expect(manager.currentAudiobook?.currentPosition == 1_200)
        #expect(manager.currentAudiobook?.latestPosition == 1_200)
        #expect(manager.undoSeekOrigin == 900)
        manager.undoLastSeek()
        #expect(manager.getCurrentTime() == 900)
        #expect(manager.undoSeekOrigin == nil)
    }

    @Test("Seconds, until the listener chooses otherwise")
    func fallback() {
        #expect(TrackButtons.fallback == .seconds)
        #expect(SettingsSync.sharedKeys.contains(TrackButtons.key))
    }
}
