import Foundation
import LibraryModels

/// The chapter notes and the recaps, through the listener's ChatGPT. A chapter goes whole, so unlike the
/// on-device model it reads the end knowing the beginning.
struct ChatGPTRecapMind: RecapMind {
    let writer = ChapterNoteModel.Writer.chatGPT
    let version = 1
    let language: String
    let ask: ChatGPTLibrarian.Ask

    init(
        language: String = DeviceLibrarian.displayLanguage,
        ask: @escaping ChatGPTLibrarian.Ask = { try await ChatGPTAccount.shared.answer($0, for: .recap) }
    ) {
        self.language = language
        self.ask = ask
    }

    func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String {
        try await write(
            "This is a chapter of \(book.line), as a machine heard it: names may be misspelled.\n\n\(transcript)\n\n"
                + "Write what happens in it: two or three short sentences, 45 words at most."
        )
    }

    func recap(of notes: [String], in book: RecapBook) async throws -> String {
        try await write(
            "These notes say what happened lately in \(book.line), the oldest first:\n\n\(notes.joined(separator: "\n"))\n\n"
                + "Someone comes back to it after many days. Write what a voice reads them before it goes on: five or six "
                + "short sentences, 75 words at most, in the order things happened, ending with where things stand."
        )
    }

    private func write(_ prompt: String) async throws -> String {
        do {
            let text = RecapText.tidy(try await ask(ChatGPTAPI.Question(
                instructions: """
                    You keep notes for someone who listens to audiobooks, so they find the thread again. Tell only what \
                    the text you are given tells: who does what, where, and what changes. In a book that tells no story, \
                    give its main ideas. You may know this book: add nothing from memory, and never hint at what comes \
                    next. Present tense, plain short sentences, no opinion, no introduction, no title, no list, no \
                    Markdown. Write in \(language), whatever the language of the text.
                    """,
                messages: [.init(role: .user, text: prompt)]
            )))
            guard !text.isEmpty else { throw RecapFailure.unwritable }
            return text
        } catch let failure as ChatGPTFailure {
            throw RecapFailure(failure)
        }
    }
}

extension RecapFailure {
    init(_ failure: ChatGPTFailure) {
        self = switch failure {
        case .signedOut: .signedOut
        case .limitReached: .limitReached
        case .notEligible: .notEligible
        // Taken back: whoever writes from now on can start again.
        case .busy, .offline, .withdrawn: .later
        case .refused, .unreadable, .unsupported: .unwritable
        }
    }
}
