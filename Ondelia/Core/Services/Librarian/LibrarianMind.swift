import Foundation

/// What is put to whoever answers for the Librarian: the listener's message, and all there is to answer
/// it with.
struct LibrarianRequest: Sendable {
    struct Exchange: Sendable, Equatable {
        let listener: String
        let librarian: String
        var book: String?
    }

    let message: String
    /// The conversation so far, oldest first.
    var earlier: [Exchange] = []
    let shelf: LibrarianShelf
    /// The audiobooks and collections already offered in this conversation.
    var offered: Set<String> = []
    /// Those offered that the listener does not have.
    var offeredElsewhere: [BookIdentity] = []
    var tastes: [String] = []
    /// Just offered in answer to `message`, and refused by the app: see `LibrarianAnswer.checked(for:)`.
    var refused: String?
    /// "Title, author", of Want to Read: no use offering them again.
    var wanted: [String] = []
    /// The listener said something that called for a person and not for a book. It is left out of `earlier`, whoever
    /// answers; only the tone it calls for remains.
    var isGentle = false

    /// The Librarian asked last time without offering a book: it does not ask twice in a row.
    var hasJustAsked: Bool { !isGentle && earlier.last.map { $0.book == nil } ?? false }

    /// What the listener is in the middle of, if anything, and what they already planned.
    var situation: String {
        let nothing = "nothing now: they are after something to start RIGHT AWAY. Do not speak of listening to it after another."
        let now = if let finished = shelf.justFinished {
            "They have finished \(finished.identity.line), and listen to \(nothing) Do not offer that one again."
        } else if let playing = shelf.playing {
            "They are listening to \(playing.identity.line)."
        } else {
            "They listen to \(nothing)"
        }
        let planned = shelf.upNext.isEmpty
            ? "Nothing waits in their “Up Next”."
            : "Waiting in their “Up Next”: \(shelf.upNext.prefix(10).joined(separator: "; ")). They know of these: offer one "
                + "only if it truly fits, and say that they had planned it."
        return now + "\n" + planned
    }
}

struct LibrarianAnswer: Sendable, Equatable {
    enum Book: Sendable, Equatable {
        /// One of the listener's, by `ShelfBook.id`.
        case shelf(String)
        /// A server's series or collection, whole, by `ShelfCollection.id`.
        case collection(String)
        case elsewhere(title: String, author: String?, duration: TimeInterval)
    }

    var say: String
    var book: Book?
    var why = ""
    /// What the listener might say next.
    var replies: [String] = []
    /// A lasting taste they just stated.
    var taste: String?
}

/// Whoever answers for the Librarian: this device, or the listener's ChatGPT.
protocol LibrarianMind: Sendable {
    func answer(_ request: LibrarianRequest) async throws -> LibrarianAnswer
}

enum LibrarianFailure: String, Error, Codable {
    /// Apple Intelligence: not on this device, not switched on, still coming.
    case deviceUnsupported, deviceOff, deviceNotReady
    /// The model would not answer that.
    case refused
    case unreadable
    case offline
    /// The listener's ChatGPT: see `ChatGPTFailure`.
    case limitReached, notEligible, busy, signedOut, withdrawn

    var message: String {
        switch self {
        case .deviceUnsupported:
            NSLocalizedString(
                "My answers need Apple Intelligence, which this device does not have.",
                comment: "The Librarian cannot answer"
            )
        case .deviceOff:
            NSLocalizedString(
                "My answers need Apple Intelligence. Turn it on in the Settings app.",
                comment: "The Librarian cannot answer"
            )
        case .deviceNotReady:
            NSLocalizedString(
                "Apple Intelligence is still getting ready. Try again in a while.",
                comment: "The Librarian cannot answer"
            )
        case .refused: ChatGPTFailure.refused.message
        case .unreadable: ChatGPTFailure.unreadable.message
        case .offline: ChatGPTFailure.offline.message
        case .limitReached: ChatGPTFailure.limitReached.message
        case .notEligible: ChatGPTFailure.notEligible.message
        case .busy: ChatGPTFailure.busy.message
        case .signedOut: ChatGPTFailure.signedOut.message
        case .withdrawn: ChatGPTFailure.withdrawn.message
        }
    }
}

extension LibrarianMind {
    /// Its answer, checked. A book that cannot be offered is not taken away in silence, under words that announce one:
    /// another is asked for, once.
    func checkedAnswer(_ request: LibrarianRequest) async throws -> LibrarianAnswer {
        let answer = try await answer(request)
        let checked = try answer.checked(for: request)
        guard checked.book == nil, let refused = answer.book.flatMap({ $0.name(on: request.shelf) }) else { return checked }
        try Task.checkCancellation()
        var again = request
        again.refused = refused
        do {
            return try await self.answer(again).checked(for: again)
        } catch where !(error is CancellationError) && (error as? LibrarianFailure) != .withdrawn {
            return checked
        }
    }
}

extension LibrarianAnswer.Book {
    /// Nil for one that is nowhere: a number nothing has.
    func name(on shelf: LibrarianShelf) -> String? {
        switch self {
        case .shelf(let id): shelf[id]?.identity.line
        case .collection(let id): shelf.collections.first { $0.id == id }?.name
        case .elsewhere(let title, let author, _):
            title.isEmpty ? nil : BookIdentity(title: String(title.prefix(120)), author: author.map { String($0.prefix(80)) }).line
        }
    }
}

extension LibrarianRequest {
    /// For whoever has to find another. Not why: it may be a book finished and deleted, which ChatGPT is not told of.
    var refusal: String? {
        refused.map {
            "You just answered this message with \($0), which the app cannot offer. Answer again with another book, or with "
                + "none and without announcing one. Do not mention that one."
        }
    }
}

extension LibrarianAnswer {
    /// Made fit to show, whatever was written: lengths, repeats, and the rules about books, which nobody
    /// has to be trusted with.
    func checked(for request: LibrarianRequest) throws -> LibrarianAnswer {
        var answer = LibrarianAnswer(say: Self.cut(say, 320))
        guard !answer.say.isEmpty else { throw LibrarianFailure.unreadable }
        answer.book = checkedBook(for: request)
        if answer.book != nil { answer.why = Self.cut(why, 220) }
        var seen = Set<String>()
        answer.replies = Array(
            replies.map { Self.cut($0, 38) }
                .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
                .prefix(3)
        )
        // What is said on a bad day is no taste.
        if !request.isGentle, let taste = taste.map({ Self.cut($0, 60) }), !taste.isEmpty,
           taste.split(separator: " ").count <= 7,
           !request.tastes.contains(where: { $0.caseInsensitiveCompare(taste) == .orderedSame }) {
            answer.taste = taste
        }
        return answer
    }

    /// Nil for the audiobook playing, a finished one, deleted since or not, and one offered before, in whatever
    /// edition. A book the listener has is offered as theirs, whatever title it was given.
    private func checkedBook(for request: LibrarianRequest) -> Book? {
        switch book {
        case nil:
            return nil
        case .shelf(let id):
            guard let owned = request.shelf[id], !request.shelf.isClosed(owned, offered: request.offered) else { return nil }
            return book
        case .collection(let id):
            return request.shelf.openCollections(offered: request.offered).contains { $0.id == id } ? book : nil
        case .elsewhere(let title, let author, let duration):
            let title = Self.cut(title, 120)
            guard !title.isEmpty else { return nil }
            let author = author.map { Self.cut($0, 80) }.flatMap { $0.isEmpty ? nil : $0 }
            let identity = BookIdentity(title: title, author: author, duration: duration)
            if let owned = request.shelf.books.first(where: { BookLikeness($0.identity, identity) == .same }) {
                return LibrarianAnswer(say: say, book: .shelf(owned.id)).checkedBook(for: request)
            }
            guard !request.shelf.isClosed(identity, offered: request.offered),
                  !request.offeredElsewhere.contains(where: { BookLikeness($0, identity) == .same }) else { return nil }
            return .elsewhere(title: title, author: author, duration: duration)
        }
    }

    private static func cut(_ text: String, _ length: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(length))
    }
}
