import Foundation
import LibraryModels
import SwiftData
import SwiftUI
import UIKit

@MainActor
@Observable
final class AudiobookManager {
    static let shared = AudiobookManager()
    let swiftDataController: SwiftDataController
    
    var audiobooks: [AudiobookModel] = [] { didSet { libraryVersion += 1 } }
    /// Every collection, series and hand-made. See `+Collections`.
    var collections: [CollectionModel] = [] { didSet { libraryVersion += 1 } }
    /// Changes whenever either list is read again, for what is worked out from them.
    private(set) var libraryVersion = 0
    /// The audiobooks whose audio is on this device, as of the last read of the library: lists
    /// ask for every row they draw, and `hasFile` goes to the disk.
    var onDevice: Set<UUID> = []
    var collectionPrompt: CollectionPrompt?
    /// Nil when nothing is being imported or merged.
    var importProgress: ImportProgress?
    var isImporting: Bool { importProgress != nil }
    var isLoadingLibrary = false
    var importErrorMessage: String?
    var mergePrompt: MergePrompt?

    /// Where imports queue up. They run one at a time: see `+Import`.
    private let importRequests: AsyncStream<ImportRequest>.Continuation
    /// True from the moment an import starts until its merge offer has been answered.
    var isImportRunning = false
    /// The audiobooks each import has ended with since the app opened, oldest first: the first
    /// launch shows those that arrive while it is up, sent from a Mac as well as picked.
    var importedIDs: [UUID] = []
    var importRun = ImportRun()
    /// Inbox files already handed to an import, so a second scan does not import them again.
    var inboxHandedOff: Set<String> = []
    /// Speaks to VoiceOver; replaced in tests.
    @ObservationIgnored var announce: @MainActor (String) -> Void = {
        AccessibilityNotification.Announcement($0).post()
    }
    /// The titles and authors last given to Spotlight and Siri.
    @ObservationIgnored var publishedSignature: Int?
    /// See `+RemoteChanges`.
    var remoteChangeObserver: (any NSObjectProtocol)?
    var remoteRefetchTask: Task<Void, Never>?

    init(swiftDataController: SwiftDataController = .shared) {
        self.swiftDataController = swiftDataController
        let (requests, continuation) = AsyncStream.makeStream(of: ImportRequest.self)
        importRequests = continuation
        observeRemoteChanges()
        Task(priority: .userInitiated) { [weak self] in
            for await request in requests { await self?.run(request) }
        }
    }

    deinit { importRequests.finish() }

    /// Queues an import. It runs once the library is ready and the imports before it are done.
    ///
    /// One at a time is not a nicety: `importRun`, `importProgress` and the merge offer all
    /// describe *the* running import, and a second one starting under it lost its merge offer.
    ///
    /// `onImported` receives the books the import ended with — after a merge, the merged one —
    /// including books it skipped because the library already held them.
    func handleImportRequest(
        urls: [URL],
        mergesWithoutAsking: Bool = false,
        completion: ImportRequest.Completion? = nil,
        onImported: ImportRequest.ImportedHandler? = nil
    ) {
        importRequests.yield(ImportRequest(
            urls: urls, mergesWithoutAsking: mergesWithoutAsking, completion: completion, onImported: onImported
        ))
    }

    @MainActor
    /// `id` and `dateCreated` are the watch's, for a bookmark made there: the id is how a
    /// replayed event is recognised as one already applied.
    func createBookmark(
        for audiobook: AudiobookModel,
        at timestamp: TimeInterval,
        title: String,
        note: String? = nil,
        id: UUID = UUID(),
        dateCreated: Date = Date()
    ) {
        let context = swiftDataController.context
        let bookmark = BookmarkModel(
            title: title,
            note: note,
            timestamp: timestamp,
            dateCreated: dateCreated
        )
        bookmark.id = id
        
        bookmark.audiobook = audiobook
        context.insert(bookmark)

        swiftDataController.save()
        WatchSyncService.shared.pushSnapshot()
        AudiobookShelfService.shared.bookmarksChanged(for: audiobook)
    }

    /// An empty title falls back on the one a bookmark gets by itself.
    func updateBookmark(_ bookmark: BookmarkModel, title: String, note: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        bookmark.title = title.isEmpty ? BookmarkModel.defaultTitle(at: bookmark.timestamp) : title
        bookmark.note = note.isEmpty ? nil : note
        swiftDataController.save()
        WatchSyncService.shared.pushSnapshot()
        if let audiobook = bookmark.audiobook { AudiobookShelfService.shared.bookmarksChanged(for: audiobook) }
    }

    @MainActor
    func deleteBookmark(_ bookmark: BookmarkModel) {
        let context = swiftDataController.context
        let (audiobook, time) = (bookmark.audiobook, bookmark.timestamp)
        context.delete(bookmark)
        swiftDataController.save()
        WatchSyncService.shared.pushSnapshot()
        if let audiobook { AudiobookShelfService.shared.bookmarksChanged(for: audiobook, removed: time) }
    }

    // MARK: - Library Management
    @MainActor
    func deleteAudiobook(_ audiobook: AudiobookModel) {
        // Playback owns a reference to this model and writes progress into it on a timer, so it
        // has to let go before the model is deleted — otherwise the mini player keeps showing a
        // book that no longer exists and the lock screen keeps offering it.
        let audio = GlobalAudioManager.shared
        if audio.currentAudiobook?.id == audiobook.id {
            audio.unload()
        }

        PlayQueue.shared.remove(audiobook)
        removeFromAllCollections(bookID: audiobook.id)

        let fileURL = audiobook.resolvedFileURL

        // Delete from Core Data. Credits have no relationship to cascade through either.
        deleteRecordsKeyed(by: audiobook.id)
        CreditsStore.shared.deleteAll(for: audiobook.id)
        if let link = audiobook.hardcover { SeriesCatalog.forget(book: link.id) }
        swiftDataController.context.delete(audiobook)
        // The audio goes only once the deletion is saved: a failed save must not leave a row
        // that comes back without its file.
        if swiftDataController.save(), let fileURL { removeAudio(at: fileURL, of: [audiobook]) }
        refreshAudiobooks()
    }

    /// Transcript windows, AudiobookShelf links and closed Hardcover reads name a book by id and
    /// have no relationship to cascade through, so deleting the book leaves them behind.
    @MainActor
    func deleteRecordsKeyed(by bookID: UUID) {
        let context = swiftDataController.context
        let windows = try? context.fetch(
            FetchDescriptor<TranscriptWindowModel>(predicate: #Predicate { $0.audiobookID == bookID })
        )
        for window in windows ?? [] { context.delete(window) }
        let links = try? context.fetch(
            FetchDescriptor<AudiobookShelfLinkModel>(predicate: #Predicate { $0.audiobookID == bookID })
        )
        for link in links ?? [] { context.delete(link) }
        let closedReads = try? context.fetch(
            FetchDescriptor<HardcoverClosedReadModel>(predicate: #Predicate { $0.audiobookID == bookID })
        )
        for read in closedReads ?? [] { context.delete(read) }
        let notes = try? context.fetch(FetchDescriptor<ChapterNoteModel>(predicate: #Predicate { $0.audiobookID == bookID }))
        for note in notes ?? [] { context.delete(note) }
        let fixes = try? context.fetch(FetchDescriptor<NameFixModel>(predicate: #Predicate { $0.audiobookID == bookID }))
        for fix in fixes ?? [] { context.delete(fix) }
        ChapterNotes.shared.forget(bookID)
        WantedBooks.shared.forgetArrival(as: bookID)
    }
    
    @MainActor
    func update(
        _ audiobook: AudiobookModel, title: String, author: String, narrator: String, cover: CoverEdit = .keep
    ) {
        func trimmed(_ text: String) -> String? {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        // An audiobook without a title could not be told from another.
        audiobook.title = trimmed(title) ?? audiobook.title
        audiobook.author = trimmed(author)
        audiobook.narrator = trimmed(narrator)
        switch cover {
        case .keep: break
        case .remove: audiobook.coverImageData = nil
        case .replace(let jpeg): audiobook.coverImageData = jpeg
        }
        if cover != .keep { CoverImageCache.invalidate(audiobook) }
        swiftDataController.save()
        refreshAudiobooks()
        GlobalAudioManager.shared.detailsDidChange(of: audiobook)
    }

    /// What an edit does to the cover.
    enum CoverEdit: Equatable {
        case keep, remove
        /// JPEG, from `UIImage.coverJPEGData()`.
        case replace(Data)
    }
}
