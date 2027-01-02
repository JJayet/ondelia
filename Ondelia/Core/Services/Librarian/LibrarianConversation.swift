import Foundation
import LibraryModels
import Observation
import SwiftUI

/// The conversation with the Librarian. A new one each time the app starts; `LibrarianHistory` keeps the others.
@MainActor
@Observable
final class LibrarianConversation {
    static let shared = LibrarianConversation()
    static let messageLimit = 400

    struct Turn: Identifiable {
        enum State {
            case thinking
            case answered(Reply)
            case failed(LibrarianFailure)
        }

        let id = UUID()
        let message: String
        var state = State.thinking

        var reply: Reply? { if case .answered(let reply) = state { reply } else { nil } }
    }

    struct Reply {
        var say: String
        var offer: Offer?
        /// Noted on this occasion; shown for as long as it is kept.
        var taste: String?
    }

    /// A book the Librarian offers, and why.
    struct Offer {
        enum Book {
            case owned(ShelfBook)
            case elsewhere(WantedBook)
            /// Not one book but a server's series or collection.
            case collection(ShelfCollection)
        }

        let book: Book
        let why: String

        var title: String {
            switch book {
            case .owned(let book): book.title
            case .elsewhere(let book): book.title
            case .collection(let collection): collection.name
            }
        }

        var author: String? {
            switch book {
            case .owned(let book): book.author
            case .elsewhere(let book): book.author
            case .collection(let collection): collection.author
            }
        }

        var duration: TimeInterval {
            switch book {
            case .owned(let book): book.duration
            case .elsewhere(let book): book.duration
            case .collection(let collection): collection.duration
            }
        }
    }

    /// Under which it is kept.
    private(set) var id = UUID()
    private(set) var turns: [Turn] = []
    /// What the listener might answer, one tap away.
    private(set) var replies: [String] = []
    /// The answer takes its time: another line says so.
    private(set) var isSlow = false
    /// In the field, not sent yet.
    var draft = ""

    @ObservationIgnored private var asking: Task<Void, Never>?
    @ObservationIgnored private let mind: @MainActor () -> any LibrarianMind
    @ObservationIgnored private let shelf: @MainActor () -> LibrarianShelf
    @ObservationIgnored private let tastes: LibrarianTastes
    @ObservationIgnored private let wanted: WantedBooks
    @ObservationIgnored private let look: @MainActor (WantedBook) async -> WantedBook?
    @ObservationIgnored private let history: LibrarianHistory
    /// For VoiceOver: nothing else says that the answer is there, or that none will come.
    @ObservationIgnored private let announce: @MainActor (String) -> Void

    /// Off, it is nowhere but in Settings. On unless the listener says otherwise.
    static let isOnKey = "librarian.isOn"

    /// Why nobody can answer; nil when somebody can.
    static var silence: LibrarianFailure? {
        #if DEBUG
        if isStaged { return nil }
        #endif
        return hasChatGPT ? nil : DeviceLibrarian.unavailability
    }
    /// The listener came to the end of the one in the player: they are after what to start now.
    static var finishedBook: AudiobookModel? {
        GlobalAudioManager.shared.currentAudiobook.flatMap { $0.isFinished ? $0 : nil }
    }
    static var noAnswer: String { NSLocalizedString("I couldn’t answer you.", comment: "The Librarian: no answer came") }
    static var hasChatGPT: Bool { ChatGPTAccount.shared.answers(for: .librarian) }

    static func chosenMind() -> any LibrarianMind {
        if hasChatGPT { ChatGPTLibrarian() } else { DeviceLibrarian() }
    }

    init(
        tastes: LibrarianTastes = .shared, wanted: WantedBooks = .shared,
        shelf: @escaping @MainActor () -> LibrarianShelf = LibrarianShelf.current,
        mind: @escaping @MainActor () -> any LibrarianMind = LibrarianConversation.chosenMind,
        look: @escaping @MainActor (WantedBook) async -> WantedBook? = HardcoverService.onHardcover,
        history: LibrarianHistory = .shared,
        announce: @escaping @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    ) {
        self.tastes = tastes
        self.wanted = wanted
        self.shelf = shelf
        self.mind = mind
        self.look = look
        self.history = history
        self.announce = announce
    }

    #if DEBUG
    private static var isStaged = false

    /// For screenshots: `turns` as if they had been said, on a device that could answer.
    func show(_ turns: [Turn], replies: [String]) {
        Self.isStaged = true
        self.turns = turns
        self.replies = replies
    }
    #endif

    var isThinking: Bool { if case .thinking? = turns.last?.state { true } else { false } }

    /// The turns that offer a book, oldest first.
    var offers: [(turn: UUID, offer: Offer)] {
        turns.compactMap { turn in turn.reply?.offer.map { (turn.id, $0) } }
    }

    // MARK: - Talking

    func send(_ text: String) {
        let message = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.messageLimit))
        guard !message.isEmpty, !isThinking else { return }
        draft = ""
        turns.append(Turn(message: message))
        ask()
    }

    /// Takes the last message back, to be said another way.
    func stop() {
        guard isThinking, let turn = turns.popLast() else { return }
        asking?.cancel()
        draft = turn.message
        replies = []
    }

    func retry() {
        guard case .failed? = turns.last?.state else { return }
        turns[turns.count - 1].state = .thinking
        ask()
    }

    func startOver() {
        asking?.cancel()
        id = UUID()
        turns = []
        replies = []
    }

    /// One of the previous ones, to read again or carry on.
    func open(_ kept: LibrarianHistory.Conversation) {
        startOver()
        id = kept.id
        turns = kept.turns.map(\.turn)
    }

    private func ask() {
        guard let turn = turns.last else { return }
        replies = []
        isSlow = false
        // Nobody waits for a model there, and no model writes it.
        if Distress.isVoiced(in: turn.message) {
            settle(turn.id, .answered(Reply(say: Distress.answer())))
            return
        }
        let request = request(for: turn.message, after: turns.dropLast())
        let mind = mind()
        asking = Task { [weak self] in
            let slow = Task { [weak self] in
                try await Task.sleep(for: .seconds(7))
                self?.isSlow = true
            }
            defer { slow.cancel() }
            do {
                let answer = try await mind.checkedAnswer(request)
                guard !Task.isCancelled else { return }
                self?.receive(answer, to: turn.id, on: request.shelf)
            } catch LibrarianFailure.withdrawn {
                // The listener went back to this device meanwhile: it answers instead.
                guard !Task.isCancelled else { return }
                self?.ask()
            } catch {
                // Stopped: the turn is gone already.
                guard !Task.isCancelled else { return }
                self?.settle(turn.id, .failed(error as? LibrarianFailure ?? .offline))
            }
        }
    }

    /// Everything there is to answer with.
    func request(for message: String, after earlier: some Sequence<Turn>) -> LibrarianRequest {
        var request = LibrarianRequest(message: message, shelf: shelf(), tastes: tastes.notes)
        for turn in earlier {
            // Said to this app alone, which answered by itself: no model is ever shown it.
            guard !Distress.isVoiced(in: turn.message) else {
                request.isGentle = true
                continue
            }
            guard let reply = turn.reply else { continue }
            request.earlier.append(.init(listener: turn.message, librarian: reply.say, book: reply.offer?.title))
            switch reply.offer?.book {
            case .owned(let book): request.offered.insert(book.id)
            case .elsewhere(let book): request.offeredElsewhere.append(book.identity)
            case .collection(let collection): request.offered.insert(collection.id)
            case nil: break
            }
        }
        request.wanted = wanted.books.map(\.identity.line)
        return request
    }

    private func receive(_ answer: LibrarianAnswer, to turn: UUID, on shelf: LibrarianShelf) {
        let book: Offer.Book? = switch answer.book {
        case .shelf(let id): shelf[id].map(Offer.Book.owned)
        case .collection(let id): shelf.collections.first { $0.id == id }.map(Offer.Book.collection)
        case .elsewhere(let title, let author, let duration):
            .elsewhere(WantedBook(
                title: title, author: author, duration: duration, reason: answer.why.isEmpty ? nil : answer.why, source: .librarian
            ))
        case nil: nil
        }
        if let taste = answer.taste { tastes.keep(taste) }
        replies = answer.replies
        settle(turn, .answered(Reply(
            say: answer.say, offer: book.map { Offer(book: $0, why: answer.why) }, taste: answer.taste
        )))
        if case .elsewhere(let book)? = book { illustrate(book, in: turn) }
    }

    /// A book the listener does not have comes with its name only: its cover follows.
    private func illustrate(_ book: WantedBook, in id: UUID) {
        Task { [look, weak self] in
            guard let found = await look(book), let self, let index = turns.firstIndex(where: { $0.id == id }),
                  var reply = turns[index].reply, let offer = reply.offer
            else { return }
            reply.offer = Offer(book: .elsewhere(found), why: offer.why)
            turns[index].state = .answered(reply)
            history.keep(turns, as: self.id)
        }
    }

    private func settle(_ id: UUID, _ state: Turn.State) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        isSlow = false
        turns[index].state = state
        switch state {
        case .thinking: break
        case .answered(let reply):
            history.keep(turns, as: self.id)
            announce([reply.say, reply.offer?.title].compactMap { $0 }.joined(separator: " "))
        case .failed(let failure):
            announce(Self.noAnswer + " " + failure.message)
        }
    }
}
