import Foundation
import LibraryModels
import SwiftData
import UIKit

extension AudiobookManager {
    // MARK: - One import, start to finish

    /// Imports what was asked for, offers the merge if there is one to offer, and hands the
    /// books back. The next import starts after that: the books are still needed while the
    /// offer is on screen.
    func run(_ request: ImportRequest) async {
        await waitUntilObserved { self.swiftDataController.isLoaded && !self.isLoadingLibrary }
        isImportRunning = true
        defer {
            isImportRunning = false
            lookForWantedBooks()
        }

        // Picking every file of a folder is the same ambiguity as picking the folder itself,
        // so both end up offering the same merge once the files are safely in the library.
        let isMultiFilePick = isMultiFileAudioPick(request.urls)
        importRun = ImportRun()
        // Often nil: see `commonAudioFolder`. `importAudiobook` fills it from the album tag.
        importRun.mergeTitle = commonAudioFolder(of: request.urls)?.lastPathComponent
        let failed = await importItems(request.urls)
        // One book, of which some is missing: none of it, rather than a book with a hole.
        if request.mergesWithoutAsking, failed.contains(where: \.canRetry) { dropPartialBook() }
        request.completion?(failed)

        // A merge is offered for one source: a lone folder or archive, or a pick of several
        // audio files. A mixed pick of files and folders has no single answer worth suggesting.
        let imported = await mergeIfWanted(
            offers: isMultiFilePick || request.urls.count == 1, mergesWithoutAsking: request.mergesWithoutAsking
        )
        importRun = ImportRun()
        request.onImported?(imported)
        // The handler can delete a book it merged into another (a streamed AudiobookShelf book
        // taking over its download); a deleted model must not reach the matcher.
        let remaining = imported.filter { !$0.isDeleted && $0.modelContext != nil }
        importedIDs += remaining.map(\.id)
        // A server download says so where it was asked for.
        if !request.mergesWithoutAsking, !remaining.isEmpty {
            announce(String(
                format: NSLocalizedString("%d audiobooks imported", comment: "VoiceOver: an import is over"),
                remaining.count
            ))
        }
        // No-op unless Hardcover auto-match is switched on and a token is saved.
        Task { await HardcoverService.shared.autoMatch(remaining) }
    }

    /// Imports each of `urls`, and returns those that did not import, or not whole.
    private func importItems(_ urls: [URL]) async -> [FailedImport] {
        let interval = Log.signposter.beginInterval("Import", "\(urls.count) items")
        defer { Log.signposter.endInterval("Import", interval) }
        importProgress = ImportProgress(total: urls.count)
        defer { importProgress = nil }

        var failed: [FailedImport] = []
        // Neither the document picker nor a directory listing promises an order, and import order
        // is the only record of it: titles come from file metadata and say nothing about sequence.
        for url in urls.sorted(by: {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }) {
            importProgress?.fileName = url.lastPathComponent
            importRun.failures = []
            // Every import that ends with a book, new or already held, adds it to the run.
            let booksBefore = importRun.books.count
            await importItem(at: url)
            importProgress?.completed += 1

            let isEmpty = importRun.books.count == booksBefore
            // Never without a word why.
            if isEmpty, importRun.failures.isEmpty { reportImportFailure(.noAudio(url.lastPathComponent)) }
            let canRetry = importRun.failures.contains(where: \.canRetry)
            // A folder of which one file did not fit is worth keeping as a whole: the
            // files that made it are recognised next time.
            if isEmpty || canRetry { failed.append(FailedImport(url: url, canRetry: canRetry)) }
        }
        return failed
    }

    /// Off the main actor, as is everything it calls that reads or copies files.
    private nonisolated func importItem(at url: URL) async {
        Log.library.debug("📂 Processing import: \(url.lastPathComponent)")
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        var isDirectory: ObjCBool = false
        if url.pathExtension.lowercased() == "zip" {
            await importZIPAudiobook(from: url)
        } else if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
            await importAudiobookFolder(from: url)
        } else {
            await importAudiobook(from: url)
        }
    }

    nonisolated func importZIPAudiobook(from zipURL: URL) async {
        Log.library.debug("📦 AudiobookManager: Starting ZIP audiobook import from: \(zipURL.lastPathComponent)")

        let extracted: (folder: URL, root: URL)
        do {
            extracted = try ZIPImporter.importZIPFile(from: zipURL)
        } catch {
            await reportImportFailure(error)
            return
        }

        // Import the extracted folder using existing folder import logic
        await importAudiobookFolder(from: extracted.folder)
        // Audio at the archive's root sits in the extraction folder, named by a UUID: the
        // archive's own name is the one to suggest for the merge.
        if extracted.folder == extracted.root {
            let name = zipURL.deletingPathExtension().lastPathComponent
            await MainActor.run { importRun.mergeTitle = name }
        }

        // Delete the extraction root itself. Walking two parents up from the audiobook folder
        // landed on the app's whole temporary directory whenever the archive held its audio at
        // the root, because the folder returned then *is* the extraction root.
        ZIPImporter.cleanupDirectory(at: extracted.root)

        Log.library.debug("✅ AudiobookManager: ZIP audiobook import completed")
    }

    // MARK: - What came of it

    /// Does nothing once the import is over: the copy reports from off the main actor.
    func updateProgress(_ change: @Sendable (inout ImportProgress) -> Void) {
        guard var progress = importProgress else { return }
        change(&progress)
        importProgress = progress
    }

    /// Every import that ends with a book adds it, whether the import made it or found it.
    @MainActor
    func addToRun(_ audiobook: AudiobookModel, isNew: Bool = false) {
        importRun.books.append(audiobook)
        if isNew { importRun.added.insert(audiobook.id) }
    }

    /// Tells the listener why something did not import.
    @MainActor
    func reportImportFailure(_ error: ImportError) {
        // The book and its chapters are still pending in the shared context. Without this the
        // next successful save would persist them, pointing at audio deleted since.
        if case .notSaved = error { swiftDataController.context.rollback() }
        importRun.failures.append(error)
        importErrorMessage = error.localizedDescription
    }

    /// Takes back what an import known to be one book added, when part of it did not import.
    @MainActor
    private func dropPartialBook() {
        let added = importRun.books.filter { importRun.added.contains($0.id) }
        importRun.books.removeAll()
        for book in added { deleteAudiobook(book) }
    }
}
