import AudiobookShelfClient
import Foundation
import LibraryModels

// MARK: - A Collection in Up Next
extension AudiobookManager {
    /// Adds `entries`, what is left of the Collection `id`, to Up Next as one, in the order given:
    /// right after the audiobook playing, or on the end.
    ///
    /// The server's audiobooks join the Library for it, one at a time, and stream until they are
    /// downloaded. Each takes its place as it arrives, so the first ones never wait for the last.
    func addToUpNext(_ entries: [LibraryEntry], of id: UUID, named name: String, next: Bool) {
        let queue = PlayQueue.shared
        let audio = GlobalAudioManager.shared
        let books = entries.compactMap(\.book)
        queue.add(books, of: id, named: name, next: next)
        guard books.count < entries.count else { return }

        Task {
            let service = AudiobookShelfService.shared
            var isAdded = !books.isEmpty
            var earlier: Set<UUID> = []
            for entry in entries {
                switch entry {
                case .book(let book):
                    earlier.insert(book.id)
                case .server(let item):
                    // One already on its way in is being opened: it is about to play.
                    guard !service.preparingStreams.contains(item.id) else { continue }
                    // The server did not answer, and has said so: the others would say it again.
                    guard let book = await service.streamingBook(for: item) else { return }
                    guard !book.isFinished, audio.currentAudiobook?.id != book.id else { continue }
                    if isAdded {
                        guard queue.insert(book, in: id, after: earlier) else { return }
                    } else {
                        queue.add([book], of: id, named: name, next: next)
                        isAdded = true
                    }
                    earlier.insert(book.id)
                }
            }
        }
    }
}

extension CollectionGroup {
    /// What there is still to hear of it, in its order: neither finished nor in the player.
    @MainActor
    var toHear: [LibraryEntry] {
        let service = AudiobookShelfService.shared
        let playing = GlobalAudioManager.shared.currentAudiobook?.id
        return volumes(showMissing: false).compactMap { volume -> LibraryEntry? in
            switch volume {
            case .owned(let book, _): book.isFinished || book.id == playing ? nil : .book(book)
            // It may be in the Library already, on its way into the collection.
            case .server(let item, _):
                if service.isFinished(item.id) {
                    nil
                } else if let book = service.libraryBooks[item.id] {
                    book.isFinished || book.id == playing ? nil : .book(book)
                } else {
                    .server(item)
                }
            case .missing: nil
            }
        }
    }

    /// Whether what is left of it waits in Up Next: added whole, or book by book.
    @MainActor
    var isInUpNext: Bool {
        let queue = PlayQueue.shared
        if queue.holds(id, after: GlobalAudioManager.shared.currentAudiobook) { return true }
        let left = toHear
        return !left.isEmpty && left.allSatisfy { entry in
            guard let book = entry.book else { return false }
            return queue.contains(book)
        }
    }

    @MainActor
    func addToUpNext(next: Bool) {
        AudiobookManager.shared.addToUpNext(toHear, of: id, named: name, next: next)
    }

    @MainActor
    func removeFromUpNext() {
        PlayQueue.shared.remove(toHear.compactMap(\.book), of: id)
    }
}

extension AudiobookShelfAPI.Series {
    /// What there is still to hear of it, in its order: neither finished nor in the player.
    @MainActor
    var toHear: [LibraryEntry] {
        let service = AudiobookShelfService.shared
        let linked = service.libraryBooks
        let playing = GlobalAudioManager.shared.currentAudiobook?.id
        return (books ?? []).compactMap { item in
            guard !service.isFinished(item.id) else { return nil }
            guard let book = linked[item.id] else { return .server(item) }
            return book.isFinished || book.id == playing ? nil : .book(book)
        }
    }

    /// On the end of Up Next, for a server series or collection with nothing in the Library yet.
    @MainActor
    func addToUpNext() {
        AudiobookManager.shared.addToUpNext(toHear, of: AudiobookShelfCatalog.collectionID(for: self), named: name, next: false)
    }
}
