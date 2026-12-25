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
    /// The audiobooks already offered in this conversation.
    var offered: Set<String> = []
    /// "Title, author" of books offered that the listener does not have.
    var offeredElsewhere: [String] = []
    var tastes: [String] = []
    /// "Title, author", of Want to Read: no use offering them again.
    var wanted: [String] = []

    /// The Librarian asked last time without offering a book: it does not ask twice in a row.
    var hasJustAsked: Bool { earlier.last.map { $0.book == nil } ?? false }
}

struct LibrarianAnswer: Sendable, Equatable {
    enum Book: Sendable, Equatable {
        /// One of the listener's, by `ShelfBook.id`.
        case shelf(String)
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
    /// The listener's plan has nothing left for now.
    case limitReached
    case signedOut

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
        case .refused:
            NSLocalizedString("I can’t answer that one. Try saying it another way.", comment: "The Librarian cannot answer")
        case .unreadable:
            NSLocalizedString("The answer came back incomplete.", comment: "The Librarian cannot answer")
        case .offline:
            NSLocalizedString("The answer did not arrive. Check your connection.", comment: "The Librarian cannot answer")
        case .limitReached:
            NSLocalizedString("Your ChatGPT plan has reached its limit for now.", comment: "The Librarian cannot answer")
        case .signedOut:
            NSLocalizedString("ChatGPT no longer recognizes you. Connect it again.", comment: "The Librarian cannot answer")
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
        if let taste = taste.map({ Self.cut($0, 60) }), !taste.isEmpty, taste.split(separator: " ").count <= 8,
           !request.tastes.contains(where: { $0.caseInsensitiveCompare(taste) == .orderedSame }) {
            answer.taste = taste
        }
        return answer
    }

    /// Nil for the audiobook playing and for one offered before. A book the listener has is offered as
    /// theirs, whatever title it was given.
    private func checkedBook(for request: LibrarianRequest) -> Book? {
        switch book {
        case nil:
            return nil
        case .shelf(let id):
            guard request.shelf[id] != nil, id != request.shelf.currentID, !request.offered.contains(id) else { return nil }
            return book
        case .elsewhere(let title, let author, let duration):
            let title = Self.cut(title, 120)
            guard !title.isEmpty else { return nil }
            let author = author.map { Self.cut($0, 80) }.flatMap { $0.isEmpty ? nil : $0 }
            let identity = BookIdentity(title: title, author: author, duration: duration)
            if let owned = request.shelf.books.first(where: { BookLikeness($0.identity, identity) == .same }) {
                return LibrarianAnswer(say: say, book: .shelf(owned.id)).checkedBook(for: request)
            }
            return .elsewhere(title: title, author: author, duration: duration)
        }
    }

    private static func cut(_ text: String, _ length: Int) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(length))
    }
}
