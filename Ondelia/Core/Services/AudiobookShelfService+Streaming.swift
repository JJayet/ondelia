import AudiobookShelfClient
import Foundation
import LibraryModels
import Playback
import SwiftData

/// Playing a server book without downloading it.
///
/// A streamed book is an ordinary library entry with no file, linked to its server item, so
/// progress, bookmarks, statistics, Continue Reading, Now Playing, CarPlay and iCloud sync all
/// treat it like any other book. The player asks here for its tracks when it has no file.
extension AudiobookShelfService {
    /// The server item a library book came from, if any.
    ///
    /// Memoised per `linksVersion`, like `libraryBooks`: this is asked on every progress write
    /// and by every row that offers streaming, and would otherwise fetch each time.
    func itemID(for book: AudiobookModel) -> String? {
        guard SwiftDataController.shared.isLoaded else { return nil }
        let version = linksVersion
        if let cached = itemIDsCache, cached.version == version { return cached.items[book.id] }
        var items: [UUID: String] = [:]
        for link in Self.links() where items[link.audiobookID] == nil {
            items[link.audiobookID] = link.itemID
        }
        itemIDsCache = (version, items)
        return items[book.id]
    }

    /// Whether the book can play from the server: linked, signed in to its server, and not on
    /// this device.
    func canStream(_ book: AudiobookModel) -> Bool {
        guard !AudiobookManager.shared.hasFile(book), let item = itemID(for: book) else { return false }
        return session(forItem: item) != nil
    }

    /// Downloads a streamed book, sized from the catalogue when it lists the item.
    func download(_ book: AudiobookModel, byListener: Bool = true) {
        guard let item = itemID(for: book) else { return }
        let size = AudiobookShelfCatalog.shared.items.first { $0.id == item }?.size
        download(id: item, title: book.title ?? "", author: book.author, size: size, byListener: byListener)
    }

    /// The book's timeline on the server, or nil when it is not a book to stream. A failed
    /// request is reported through `problem` and also returns nil; the load then fails.
    func streamTracks(for book: AudiobookModel) async -> [AudiobookTrack]? {
        guard canStream(book), let item = itemID(for: book), let (server, token) = session(forItem: item) else { return nil }
        do {
            return try await AudiobookShelfAPI.streamTracks(server: server, token: token, item: item).map(AudiobookTrack.init)
        } catch {
            Log.audio.error("AudiobookShelf: stream unavailable: \(error.localizedDescription)")
            problem = Problem(
                title: NSLocalizedString("Couldn't Play", comment: "AudiobookShelf: streaming failed title"),
                message: error.localizedDescription
            )
            return nil
        }
    }

    /// The library entry to stream `item` under, or nil after reporting why there is none.
    /// A second tap while the first is still fetching is ignored rather than making a twin.
    func streamingBook(for item: AudiobookShelfAPI.Item) async -> AudiobookModel? {
        guard !preparingStreams.contains(item.id) else { return nil }
        preparingStreams.insert(item.id)
        defer { preparingStreams.remove(item.id) }
        do {
            return try await libraryBook(for: item)
        } catch {
            // The listener chose something else meanwhile.
            guard !Task.isCancelled else { return nil }
            problem = Problem(
                title: NSLocalizedString("Couldn't Play", comment: "AudiobookShelf: streaming failed title"),
                message: error.localizedDescription
            )
            return nil
        }
    }

    /// The library entry for `item`: the existing one, or a new one made from the server's
    /// metadata, chapters and cover.
    func libraryBook(for item: AudiobookShelfAPI.Item) async throws -> AudiobookModel {
        try await libraryBook(itemID: item.id, title: item.title, author: item.author, duration: item.media.duration)
    }

    /// `id` is the watch's, when the watch streamed the book first and already uses that id.
    func libraryBook(
        itemID: String,
        id: UUID = UUID(),
        title: String = "",
        author: String? = nil,
        duration: Double? = nil
    ) async throws -> AudiobookModel {
        if let existing = libraryBooks[itemID] { return existing }
        guard let (server, token) = session(forItem: itemID) else { throw AudiobookShelfAPI.Failure.http(401) }

        let playback = try await AudiobookShelfAPI.playbackItem(server: server, token: token, item: itemID)
        let cover = try? await AudiobookShelfAPI.data(
            for: AudiobookShelfAPI.coverRequest(server: server, token: token, item: itemID, width: 800)
        )

        let book = AudiobookModel(
            id: id,
            title: playback.media.metadata.title ?? title,
            author: playback.author ?? author,
            narrator: playback.narrator,
            fileURL: nil,
            duration: playback.media.duration ?? duration ?? 0,
            coverImageData: (cover?.1 as? HTTPURLResponse)?.statusCode == 200 ? cover?.0 : nil
        )
        // Decoded now: the server's cover would turn grey in the Library while its own is.
        _ = await CoverImageCache.load(for: book, tier: CoverImageCache.tiers[CoverImageCache.tiers.count - 1])
        // All that took a while; a tap on the same book in the meantime may have made it.
        if let existing = libraryBooks[itemID] { return existing }

        let context = SwiftDataController.shared.context
        context.insert(book)
        for (index, chapter) in (playback.media.chapters ?? []).enumerated() {
            let row = ChapterModel(
                title: chapter.title,
                chapterNumber: Int16(clamping: index + 1),
                startTime: chapter.start,
                endTime: chapter.end
            )
            context.insert(row)
            row.audiobook = book
        }
        Self.insertLink(audiobookID: book.id, itemID: itemID, serverID: account(forItem: itemID)?.id, context: context)
        SwiftDataController.shared.save()
        linksDidChange()
        AudiobookManager.shared.fetchAudiobooks()
        // Joining is this book's import: matched to Hardcover like one. No-op unless auto-match is on.
        Task { await HardcoverService.shared.autoMatch([book]) }
        return book
    }

    /// A download of a book the user was streaming: the downloaded file moves onto the entry
    /// that holds their position, bookmarks and statistics, and the entry the import just made
    /// goes. Otherwise the library would hold the book twice.
    static func adopt(_ imported: AudiobookModel, into streamed: AudiobookModel, context: ModelContext) {
        streamed.fileURL = imported.fileURL
        if imported.duration > 0 { streamed.duration = imported.duration }
        if streamed.coverImageData == nil { streamed.coverImageData = imported.coverImageData }
        // The file's own chapters: they are the ones measured against the audio now on disk.
        let moving = imported.chapters
        if !moving.isEmpty {
            for chapter in streamed.chapters { context.delete(chapter) }
            for chapter in moving { chapter.audiobook = streamed }
        }
        let importedID = imported.id
        let links = try? context.fetch(
            FetchDescriptor<AudiobookShelfLinkModel>(predicate: #Predicate { $0.audiobookID == importedID })
        )
        for link in links ?? [] { context.delete(link) }
        // Not `deleteAudiobook`: that also deletes the file, which now belongs to `streamed`.
        context.delete(imported)
    }
}

extension AudiobookShelfService {
    /// The server a Library audiobook's item lives on.
    func serverID(for book: AudiobookModel) -> String? {
        guard let item = itemID(for: book) else { return nil }
        var descriptor = FetchDescriptor<AudiobookShelfItemServerModel>(predicate: #Predicate { $0.itemID == item })
        descriptor.fetchLimit = 1
        return (try? SwiftDataController.shared.context.fetch(descriptor))?.first?.serverID ?? primary?.id
    }

    /// Deletes a downloaded book's audio from this device; it streams from then on, keeping its
    /// position and bookmarks. The stored path stays: another device may hold the file there.
    func removeDownload(_ book: AudiobookModel) {
        guard itemID(for: book) != nil, let file = book.resolvedFileURL else { return }
        let audio = GlobalAudioManager.shared
        if audio.currentAudiobook?.id == book.id {
            audio.persistProgress()
            audio.unload()
        }
        AudiobookManager.shared.removeAudio(at: file, of: [book])
        AudiobookManager.shared.refreshAudiobooks()
    }
}
