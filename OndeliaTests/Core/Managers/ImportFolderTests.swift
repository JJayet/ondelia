import Foundation
import Testing
@testable import Isora

@MainActor
struct ImportFolderTests {
    @Test("A file imported without a refetch is still in the library for the next file of the run")
    func importWithoutRefetchStillSeesTheBook() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("\(UUID().uuidString).wav")
        try UITestBootstrap.writeSilentWave(to: source, seconds: 5)

        let manager = AudiobookManager(swiftDataController: .inMemory())
        await manager.importAudiobook(from: source, refetchesLibrary: false)
        let book = try #require(manager.importRun.books.first)
        defer { if let url = book.resolvedFileURL { try? FileManager.default.removeItem(at: url) } }

        #expect(manager.audiobooks.map(\.id) == [book.id])
        // The same file again is recognised as the book just imported, not copied a second time.
        await manager.importAudiobook(from: source, refetchesLibrary: false)
        #expect(manager.importRun.books.map(\.id) == [book.id, book.id])
        #expect(manager.audiobooks.count == 1)
    }

    @Test("A folder imported as separate books ends with the library refetched")
    func folderImportRefetchesOnceAtTheEnd() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for seconds: UInt32 in [3, 4] {
            let url = folder.appendingPathComponent("\(UUID().uuidString).wav")
            try UITestBootstrap.writeSilentWave(to: url, seconds: seconds)
        }

        let manager = AudiobookManager(swiftDataController: .inMemory())
        await manager.importAudiobookFolder(from: folder)
        defer {
            for url in manager.importRun.books.compactMap(\.resolvedFileURL) {
                try? FileManager.default.removeItem(at: url)
            }
        }

        #expect(manager.importRun.books.count == 2)
        #expect(Set(manager.audiobooks.map(\.id)) == Set(manager.importRun.books.map(\.id)))
    }

    @Test("VoiceOver hears the end of an import, but not that of a server download")
    func importIsAnnounced() async throws {
        final class Spoken { var words: [String] = [] }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sources = (0..<2).map { _ in folder.appendingPathComponent("\(UUID().uuidString).wav") }
        for (index, source) in sources.enumerated() {
            try UITestBootstrap.writeSilentWave(to: source, seconds: UInt32(3 + index))
        }

        let spoken = Spoken()
        let manager = AudiobookManager(swiftDataController: .inMemory())
        manager.announce = { spoken.words.append($0) }
        defer {
            for url in manager.audiobooks.compactMap(\.resolvedFileURL) { try? FileManager.default.removeItem(at: url) }
        }

        for (index, source) in sources.enumerated() {
            let isDownload = index == 0
            manager.handleImportRequest(urls: [source], mergesWithoutAsking: isDownload)
            for _ in 0..<80 where manager.importedIDs.count <= index {
                try? await Task.sleep(for: .milliseconds(100))
            }
            #expect(manager.importedIDs.count == index + 1)
            #expect(spoken.words.count == (isDownload ? 0 : 1))
        }
    }
}
