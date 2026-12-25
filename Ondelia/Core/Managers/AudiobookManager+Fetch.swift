import Foundation
import LibraryModels
import SwiftData
import UIKit

extension AudiobookManager {
    // MARK: - Fetch Operations
    @MainActor
    func fetchAudiobooks() {
        // Prevent multiple concurrent fetch operations
        guard !isLoadingLibrary else { return }
        isLoadingLibrary = true
        // In previews or very early startup, SwiftData might not be ready yet.
        // Avoid touching the container until it's initialized to prevent fatalError.
        if !swiftDataController.isLoaded {
            if ProcessInfo.isPreview {
                // Provide preview data so Library previews are not empty
                self.audiobooks = [
                    PreviewContent.audiobook(title: "Dune", author: "Frank Herbert"),
                    PreviewContent.audiobook(title: "The Hobbit", author: "J.R.R. Tolkien"),
                    PreviewContent.audiobookLong()
                ]
            }
            // Defer real fetch until the container finishes loading.
            isLoadingLibrary = false
            Task { @MainActor in
                await self.swiftDataController.whenLoaded()
                // It can also fail to load, and is then asked for again by the listener.
                guard self.swiftDataController.isLoaded else { return }
                self.fetchAudiobooks()
            }
            return
        }
        let books = readLibrary()
        isLoadingLibrary = false
        guard let books else { return }
        CreditsDetector.shared.detectRecentImports(in: books)
        AudiobookShelfService.shared.backfillItemServers()
        AudiobookShelfHidden.shared.reload()
        mergeDuplicateAudiobooks()
        reconcileSeriesCollections()
        reconcileServerSeriesCollections()
        ChapterNotes.shared.reload()
        WantedBooks.shared.reload()
        lookForWantedBooks()
        Task { await WantedBooks.shared.syncHardcover() }
        publishLibrary()
    }

    /// Whether a book the listener wanted has come. Not in the middle of an import: its files may
    /// still be merged into one audiobook.
    func lookForWantedBooks() {
        guard !isImportRunning, !WantedBooks.shared.books.isEmpty else { return }
        WantedBooks.shared.look(
            in: audiobooks,
            on: AudiobookShelfCatalog.shared.unjoined(linked: AudiobookShelfService.shared.libraryBooks)
        )
    }

    /// Reads the library again after a change made here that adds nothing to it: a new title, a
    /// deletion, a finished audiobook. `fetchAudiobooks` also mends and regroups what imports,
    /// iCloud and servers bring.
    func refreshAudiobooks() {
        guard swiftDataController.isLoaded else { return fetchAudiobooks() }
        guard !isLoadingLibrary, readLibrary() != nil else { return }
        publishLibrary()
    }

    /// Brings `audiobooks`, `collections` and `onDevice` in line with the store. Nil when the
    /// store could not be read, which leaves them as they were.
    ///
    /// Audiobooks whose file is missing stay. Deleting them silently threw away progress and
    /// bookmarks over what is often a recoverable file, and importing the same file again
    /// restores the entry instead of duplicating it.
    private func readLibrary() -> [AudiobookModel]? {
        let interval = Log.signposter.beginInterval("Read library")
        defer { Log.signposter.endInterval("Read library", interval) }
        let descriptor = FetchDescriptor<AudiobookModel>(
            sortBy: [
                SortDescriptor(\.lastPlayed, order: .reverse),
                SortDescriptor(\.dateAdded, order: .reverse)
            ]
        )
        do {
            let fetched = try swiftDataController.context.fetch(descriptor)
            // Rows written before paths went relative hold a container-absolute path, which a
            // reinstall or a restore from backup invalidates. Rewrite them on sight.
            for book in fetched {
                book.migrateToRelativePath()
                if book.author == AudiobookModel.legacyUnknownAuthor { book.author = nil }
            }
            // Does nothing when there was nothing to rewrite.
            swiftDataController.save()
            onDevice = Set(fetched.filter { hasFile($0) }.map(\.id))
            audiobooks = fetched
            AudiobookShelfService.shared.linksDidChange()
            fetchCollections()
            return fetched
        } catch {
            Log.library.error("❌ AudiobookManager: Failed to fetch audiobooks: \(error)")
            return nil
        }
    }

    /// Tells what lives outside the app about the library: Spotlight, Siri and the watch.
    private func publishLibrary() {
        let entries = audiobooks.map {
            (id: $0.id, title: $0.title ?? AudiobookModel.unknownTitle, author: $0.author ?? AudiobookModel.unknownAuthor)
        }
        let signature = entries.map { "\($0.id)\($0.title)\($0.author)" }.sorted().hashValue
        if signature != publishedSignature {
            publishedSignature = signature
            SpotlightIndex.reindex(entries)
            // Siri's "Play <book>" phrases are built from the entities; Apple asks for this on change.
            AudiobookShortcuts.updateAppShortcutParameters()
        }
        // Every library mutation ends up here — import, delete, rename, mark as read, new
        // cover — so the watch hears about all of them.
        WatchSyncService.shared.pushSnapshot()
    }

    /// Whether lists show the audiobook as being on this device. `hasFile` asks the disk.
    func isOnDevice(_ audiobook: AudiobookModel) -> Bool { onDevice.contains(audiobook.id) }

    /// Whether the audio this entry names is on disk right now.
    /// On this device, or streamable from AudiobookShelf.
    func isPlayable(_ audiobook: AudiobookModel) -> Bool {
        hasFile(audiobook) || AudiobookShelfService.shared.canStream(audiobook)
    }

    func hasFile(_ audiobook: AudiobookModel) -> Bool {
        guard let fileURL = audiobook.resolvedFileURL else { return false }
        return FileManager.default.fileExists(atPath: fileURL.path)
    }
}
