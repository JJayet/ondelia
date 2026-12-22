import Foundation
import SwiftData
import UIKit

extension AudiobookManager {
    typealias ImportedHandler = @MainActor ([AudiobookModel]) -> Void
    /// Told the inputs that did not import, or not whole, so a caller holding the only copy of
    /// one can keep it.
    typealias ImportCompletion = @Sendable (_ failed: [FailedImport]) -> Void

    // MARK: - Import Operations
    /// Queues an import, and runs it when the library is ready and no other import is in flight.
    ///
    /// One at a time is not a nicety. `importBatch`, `pendingMergeTitle` and the
    /// progress counters all describe *the* running import, so a second run starting mid-flight
    /// resets them under the first — which is exactly how the merge offer went missing: whichever
    /// run finished second found `pendingMergeTitle` already consumed and silently offered nothing.
    ///
    /// `onImported` receives the books the import ended with — after a merge, the merged one —
    /// including books it skipped because the library already held them.
    /// - Parameter mergesWithoutAsking: the import is one book, as a server download is: its
    ///   parts are merged without offering to.
    @MainActor
    func handleImportRequest(
        urls: [URL],
        mergesWithoutAsking: Bool = false,
        completion: ImportCompletion? = nil,
        onImported: ImportedHandler? = nil
    ) {
        guard swiftDataController.isLoaded, !isLoadingLibrary, !isImportRunning else {
            Log.library.debug("📚 AudiobookManager: Busy, queueing import of \(urls.count) item(s)")
            pendingImports.append((
                urls: urls, mergesWithoutAsking: mergesWithoutAsking, completion: completion, onImported: onImported
            ))
            drainPendingImportsWhenIdle()
            return
        }

        isImportRunning = true
        self.onImported = onImported
        self.mergesWithoutAsking = mergesWithoutAsking
        importQueueTotal = urls.count
        importQueueCompleted = 0
        isImporting = true
        processImport(unsortedURLs: urls, completion: completion)
    }

    @MainActor
    private func drainPendingImportsWhenIdle() {
        guard !isDrainingImports else { return }
        isDrainingImports = true
        Task { @MainActor in
            await waitUntil {
                self.swiftDataController.isLoaded && !self.isLoadingLibrary && !self.isImportRunning
            }
            self.isDrainingImports = false
            self.processPendingImports()
        }
    }

    private nonisolated func processImport(unsortedURLs: [URL], completion: ImportCompletion? = nil) {
        // Neither the document picker nor a directory listing promises an order, and import order
        // is the only record of it: titles come from file metadata and say nothing about sequence.
        let urls = unsortedURLs.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }
        let manager = self
        Task.detached(priority: .userInitiated) {
            let interval = Log.signposter.beginInterval("Import", "\(urls.count) items")
            defer { Log.signposter.endInterval("Import", interval) }
            // Picking every file of a folder is the same ambiguity as picking the folder itself,
            // so both end up offering the same merge once the files are safely in the library.
            let isMultiFilePick = manager.isMultiFileAudioPick(urls)
            let folderName = manager.commonAudioFolder(of: urls)?.lastPathComponent
            await MainActor.run {
                manager.importBatch.removeAll()
                manager.newInBatch.removeAll()
                // Often nil: see `commonAudioFolder`. `importAudiobook` fills it from the album tag.
                manager.pendingMergeTitle = folderName
            }

            var failed: [FailedImport] = []
            for url in urls {
                Log.library.debug("📂 Processing import: \(url.lastPathComponent)")
                // Every import that ends with a book, new or already held, adds it to the batch.
                let booksBefore = await MainActor.run {
                    manager.currentImportFileName = url.lastPathComponent
                    manager.importFailures.removeAll()
                    return manager.importBatch.count
                }

                // Start accessing security-scoped resource
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }

                if url.pathExtension.lowercased() == "zip" {
                    Log.library.debug("📦 Importing ZIP file: \(url.lastPathComponent)")
                    await manager.importZIPAudiobook(from: url)
                } else {
                    var isDirectory: ObjCBool = false
                    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                        Log.library.debug("📁 Importing folder: \(url.lastPathComponent)")
                        await manager.importAudiobookFolder(from: url)
                    } else {
                        Log.library.debug("🎵 Importing single file: \(url.lastPathComponent)")
                        // A multi-file pick shares one cover question, and one merge offer, at the end.
                        await manager.importAudiobook(from: url)
                    }
                }

                let failure = await MainActor.run { () -> FailedImport? in
                    manager.importQueueCompleted += 1
                    let isEmpty = manager.importBatch.count == booksBefore
                    // Never without a word why.
                    if isEmpty, manager.importFailures.isEmpty {
                        manager.reportImportFailure(.noAudio(url.lastPathComponent))
                    }
                    let canRetry = manager.importFailures.contains(where: \.canRetry)
                    // A folder of which one file did not fit is worth keeping as a whole: the
                    // files that made it are recognised next time.
                    return isEmpty || canRetry ? FailedImport(url: url, canRetry: canRetry) : nil
                }
                if let failure { failed.append(failure) }
            }
            // One book, of which some is missing: none of it, rather than a book with a hole.
            if failed.contains(where: \.canRetry) { await manager.dropPartialBook() }
            // A merge is offered for one source: a lone folder or archive, or a pick of several
            // audio files. A mixed pick of files and folders has no single answer worth suggesting.
            await manager.finishImportBatch(offerMerge: isMultiFilePick || urls.count == 1)
            completion?(failed)
        }
    }

    @MainActor
    func processPendingImports() {
        guard !pendingImports.isEmpty, !isImportRunning else { return }

        Log.library.debug("📚 AudiobookManager: \(self.pendingImports.count) import(s) queued, starting the next")
        let next = pendingImports.removeFirst()
        handleImportRequest(
            urls: next.urls,
            mergesWithoutAsking: next.mergesWithoutAsking,
            completion: next.completion,
            onImported: next.onImported
        )
    }

    nonisolated func importZIPAudiobook(from zipURL: URL) async {
        await MainActor.run { isImporting = true }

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
            await MainActor.run { pendingMergeTitle = name }
        }

        // Delete the extraction root itself. Walking two parents up from the audiobook folder
        // landed on the app's whole temporary directory whenever the archive held its audio at
        // the root, because the folder returned then *is* the extraction root.
        ZIPImporter.cleanupDirectory(at: extracted.root)

        Log.library.debug("✅ AudiobookManager: ZIP audiobook import completed")
    }

    // MARK: - What came of it

    /// Every import that ends with a book adds it, whether the import made it or found it.
    @MainActor
    func addToBatch(_ audiobook: AudiobookModel, isNew: Bool = false) {
        importBatch.append(audiobook)
        if isNew { newInBatch.insert(audiobook.id) }
    }

    /// Tells the listener why something did not import.
    @MainActor
    func reportImportFailure(_ error: ImportError) {
        // The book and its chapters are still pending in the shared context. Without this the
        // next successful save would persist them, pointing at audio deleted since.
        if case .notSaved = error { swiftDataController.context.rollback() }
        importFailures.append(error)
        importErrorMessage = error.localizedDescription
    }

    /// Takes back what an import known to be one book added, when part of it did not import.
    @MainActor
    private func dropPartialBook() {
        guard mergesWithoutAsking else { return }
        let added = importBatch.filter { newInBatch.contains($0.id) }
        importBatch.removeAll()
        for book in added { deleteAudiobook(book) }
    }
}
