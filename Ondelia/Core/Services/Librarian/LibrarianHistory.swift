import Foundation
import Observation

/// The conversations with the Librarian, to read again or carry on. On this device only, out of its
/// backups, and none in which the listener was in distress.
@MainActor
@Observable
final class LibrarianHistory {
    static let shared = LibrarianHistory()
    /// Past this, the oldest goes.
    static let limit = 50

    struct Conversation: Codable, Identifiable {
        let id: UUID
        /// Of the last answer.
        let date: Date
        let turns: [Turn]
    }

    /// Fields of its own: what is written has to be read by later versions, whatever becomes of the
    /// types the app talks with.
    struct Turn: Codable {
        let message: String
        let say: String
        let taste: String?
        let offer: Offer?
    }

    struct Offer: Codable {
        /// The audiobook's, for one the listener has.
        let ownedID: String?
        let title: String
        let author: String?
        let duration: TimeInterval
        let coverURL: URL?
        let hardcoverID: Int?
        /// A server's series or collection, offered whole.
        var collectionID: String?
        var bookCount: Int?
        let why: String
    }

    /// Latest first.
    private(set) var conversations: [Conversation]
    @ObservationIgnored private let file: URL

    init(folder: URL = .applicationSupportDirectory.appending(path: "Librarian")) {
        file = folder.appending(path: "conversations.json")
        conversations = (try? JSONDecoder().decode([Conversation].self, from: Data(contentsOf: file))) ?? []
    }

    /// What was answered in `turns`, over what was kept of the same conversation.
    func keep(_ turns: [LibrarianConversation.Turn], as id: UUID) {
        let answered = turns.contains { Distress.isVoiced(in: $0.message) } ? [] : turns.compactMap(Turn.init)
        let kept = answered.isEmpty ? [] : [Conversation(id: id, date: Date(), turns: answered)]
        conversations = Array((kept + conversations.filter { $0.id != id }).prefix(Self.limit))
        save()
    }

    func delete(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        save()
    }

    private func save() {
        do {
            var folder = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // On the folder: writing replaces the file, and what was set on it.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try JSONEncoder().encode(conversations).write(to: file, options: .atomic)
        } catch {
            Log.store.error("The Librarian's conversations could not be kept: \(error)")
        }
    }
}

extension LibrarianHistory.Turn {
    /// Nil without an answer.
    init?(_ turn: LibrarianConversation.Turn) {
        guard let reply = turn.reply else { return nil }
        self.init(
            message: turn.message, say: reply.say, taste: reply.taste, offer: reply.offer.map(LibrarianHistory.Offer.init)
        )
    }

    var turn: LibrarianConversation.Turn {
        .init(message: message, state: .answered(.init(say: say, offer: offer?.offer, taste: taste)))
    }
}

extension LibrarianHistory.Offer {
    init(_ offer: LibrarianConversation.Offer) {
        let (ownedID, wanted): (String?, WantedBook?) = switch offer.book {
        case .owned(let book): (book.id, nil)
        case .elsewhere(let book): (nil, book)
        case .collection: (nil, nil)
        }
        let collection: ShelfCollection? = if case .collection(let collection) = offer.book { collection } else { nil }
        self.init(
            ownedID: ownedID, title: offer.title, author: offer.author, duration: offer.duration,
            coverURL: wanted?.coverURL, hardcoverID: wanted?.hardcoverID,
            collectionID: collection?.id, bookCount: collection?.bookCount, why: offer.why
        )
    }

    var offer: LibrarianConversation.Offer {
        if let collectionID {
            let collection = ShelfCollection(
                id: collectionID, name: title, author: author, bookCount: bookCount ?? 0, duration: duration
            )
            return .init(book: .collection(collection), why: why)
        }
        guard let ownedID else {
            return .init(book: .elsewhere(WantedBook(
                title: title, author: author, duration: duration, coverURL: coverURL,
                reason: why.isEmpty ? nil : why, source: .librarian, hardcoverID: hardcoverID
            )), why: why)
        }
        return .init(book: .owned(ShelfBook(id: ownedID, title: title, author: author, duration: duration)), why: why)
    }
}
