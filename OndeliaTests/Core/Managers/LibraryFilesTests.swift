import Foundation
import LibraryModels
import SwiftData
import Testing
@testable import Isora

/// Touches the real library folder, like `RelinkTests`.
@MainActor
@Suite("Library files", .tags(.manager))
struct LibraryFilesTests {
    private func makeManager(_ books: [AudiobookModel]) -> AudiobookManager {
        let manager = AudiobookManager(swiftDataController: .inMemory())
        for book in books { manager.swiftDataController.context.insert(book) }
        manager.swiftDataController.save()
        manager.fetchAudiobooks()
        return manager
    }

    private func makeSource(named name: String, seconds: UInt32 = 5) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try UITestBootstrap.writeSilentWave(to: url, seconds: seconds)
        return url
    }

    @Test("A new file never takes the name of an entry whose audio is on another device")
    func claimedNameIsLeftAlone() async throws {
        let stem = UUID().uuidString
        let elsewhere = AudiobookModel(title: "Elsewhere", fileURL: "\(stem).wav", duration: 14_400)
        let manager = makeManager([elsewhere])
        let source = try makeSource(named: "\(stem).wav")
        defer { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }

        await manager.importAudiobook(from: source)

        let imported = try #require(manager.importRun.books.first)
        let file = try #require(imported.resolvedFileURL)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(imported.fileURL == "\(stem)_1.wav")
        #expect(manager.hasFile(imported))
        #expect(!manager.hasFile(elsewhere))
    }

    @Test("Claims are the entry's item in the library folder, wherever its audio is")
    func claims() {
        let manager = makeManager([
            AudiobookModel(title: "File", fileURL: "one.m4b", duration: 10),
            AudiobookModel(title: "In a folder", fileURL: "Two/01.mp3", duration: 10),
            AudiobookModel(title: "Old path", fileURL: "/var/old/Documents/Audiobooks/three.m4b", duration: 10),
            AudiobookModel(title: "Outside", fileURL: "/tmp/four.m4b", duration: 10),
            AudiobookModel(title: "Streamed", duration: 10)
        ])
        #expect(manager.claimedNames() == ["one.m4b", "Two", "three.m4b"])
        // The folder that fills an entry goes where the entry expects it.
        #expect(manager.claimedNames(sparing: "Two", duration: 10).contains("Two"))
        let folder = makeManager([AudiobookModel(title: "Folder", fileURL: "Three", duration: 10)])
        #expect(folder.claimedNames(sparing: "Three", duration: 10.2).isEmpty)
        #expect(folder.claimedNames(sparing: "Three", duration: 99) == ["Three"])
    }

    @Test("Deleting an audiobook keeps audio another entry plays")
    func sharedAudioIsKept() throws {
        let name = "\(UUID().uuidString).wav"
        let kept = AudiobookModel(title: "Kept", fileURL: name, duration: 10)
        // Another length, so the two are not folded into one.
        let deleted = AudiobookModel(title: "Deleted", fileURL: name, duration: 50)
        let manager = makeManager([kept, deleted])
        let file = try #require(kept.resolvedFileURL)
        _ = try AudiobookManager.makeLibraryFolder()
        try Data("x".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        manager.deleteAudiobook(deleted)
        #expect(FileManager.default.fileExists(atPath: file.path))
        manager.deleteAudiobook(kept)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("The same audiobook imported on two devices becomes one, with what was done on either")
    func duplicatesFold() throws {
        let name = "\(UUID().uuidString).m4b"
        let older = AudiobookModel(title: "Dune", fileURL: name, duration: 100, currentPosition: 10, dateAdded: Date(timeIntervalSince1970: 100))
        older.positionUpdatedAt = Date(timeIntervalSince1970: 200)
        let newer = AudiobookModel(title: "Dune", narrator: "Someone", fileURL: name, duration: 100.3, currentPosition: 60, dateAdded: Date(timeIntervalSince1970: 150))
        newer.positionUpdatedAt = Date(timeIntervalSince1970: 300)
        let other = AudiobookModel(title: "Another", fileURL: "other-\(name)", duration: 100)
        let manager = AudiobookManager(swiftDataController: .inMemory())
        let context = manager.swiftDataController.context
        for book in [older, newer, other] { context.insert(book) }
        let bookmark = BookmarkModel(title: "Here", note: nil, timestamp: 42, dateCreated: Date())
        bookmark.audiobook = newer
        context.insert(bookmark)
        context.insert(CollectionModel(name: "Mine", bookIDs: [newer.id, other.id]))
        manager.swiftDataController.save()

        manager.fetchAudiobooks()

        #expect(manager.audiobooks.count == 2)
        let kept = try #require(manager.audiobooks.first { $0.fileURL == name })
        #expect(kept.id == older.id)
        #expect(kept.currentPosition == 60)
        #expect(kept.narrator == "Someone")
        #expect(kept.bookmarks.map(\.timestamp) == [42])
        #expect(manager.collections.first?.bookIDs == [older.id, other.id])
        #expect(!manager.mergeDuplicateAudiobooks())
    }

    @Test("An entry whose chapters have not arrived yet is not folded")
    func halfSyncedIsNotFolded() {
        let name = "\(UUID().uuidString).m4b"
        let whole = AudiobookModel(title: "Dune", fileURL: name, duration: 100)
        let arriving = AudiobookModel(title: "Dune", fileURL: name, duration: 100)
        let manager = AudiobookManager(swiftDataController: .inMemory())
        let context = manager.swiftDataController.context
        for book in [whole, arriving] { context.insert(book) }
        let chapter = ChapterModel(title: "One", chapterNumber: 1, startTime: 0, endTime: 100)
        chapter.audiobook = whole
        context.insert(chapter)
        manager.swiftDataController.save()

        manager.fetchAudiobooks()
        #expect(manager.audiobooks.count == 2)
    }

    @Test("An import that does not fit says so, and is worth trying again")
    func freeSpace() throws {
        try FreeSpace.check(for: 1_000, available: FreeSpace.reserve + 1_000)
        try FreeSpace.check(for: 0, available: 10)
        let error = #expect(throws: ImportError.self) {
            try FreeSpace.check(for: 1_001, available: FreeSpace.reserve + 1_000)
        }
        #expect(error?.canRetry == true)
    }

    @Test("Files that did not import are named to whoever handed them over, and the listener is told")
    func failuresAreReported() async throws {
        let manager = makeManager([])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let failed = await withCheckedContinuation { continuation in
            manager.handleImportRequest(urls: [folder]) { continuation.resume(returning: $0) }
        }

        #expect(failed.map(\.url) == [folder])
        #expect(failed.first?.canRetry == false)
        #expect(manager.importErrorMessage?.contains(folder.lastPathComponent) == true)
    }
}

@Suite("Store set aside")
struct SetAsideStoreTests {
    @Test("A store about to be repaired is copied as it is, once")
    func copiesOnce() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "default.store")
        try Data("broken".utf8).write(to: store)
        try Data("journal".utf8).write(to: folder.appending(path: "default.store-wal"))

        try DatabaseBackupService.setAside(storeURL: store)
        try Data("repaired".utf8).write(to: store)
        try DatabaseBackupService.setAside(storeURL: store)

        let copy = DatabaseBackupService.setAsideFolder(for: store)
        #expect(try Data(contentsOf: copy.appending(path: "default.store")) == Data("broken".utf8))
        #expect(try Data(contentsOf: copy.appending(path: "default.store-wal")) == Data("journal".utf8))

        // A later failure, long after, is its own story.
        try DatabaseBackupService.setAside(storeURL: store, now: Date().addingTimeInterval(60 * 24 * 60 * 60))
        #expect(try Data(contentsOf: copy.appending(path: "default.store")) == Data("repaired".utf8))
        #expect(!FileManager.default.fileExists(atPath: copy.path + ".partial"))
    }
}

@MainActor
@Suite("Search highlight")
struct SearchHighlightTests {
    @Test("A match after a letter that folds into two is found where it is", arguments: [
        ("Der große Gatsby", "gatsby", "Gatsby"), ("Les Misérables", "misera", "Miséra"), ("ßßßß x", "x", "x")
    ])
    func highlights(text: String, query: String, expected: String) {
        let result = SearchResultRow.highlighted(text, query: query)
        let marked = result.runs.filter { $0.foregroundColor != nil }.map { String(result[$0.range].characters) }
        #expect(marked == [expected])
        #expect(String(result.characters) == text)
    }
}
