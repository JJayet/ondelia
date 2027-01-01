import Foundation
import LibraryModels

/// The audiobook a note or a recap is about, as told to who writes it.
struct RecapBook: Equatable, Sendable {
    let title: String
    var author: String?
    var unit = RecapUnit.chapter

    /// "Twenty Thousand Leagues Under the Seas, by Jules Verne"
    var line: String { author.map { "\(title), by \($0)" } ?? title }
}

extension RecapBook {
    @MainActor
    init(of audiobook: AudiobookModel) {
        self.init(
            title: audiobook.title ?? AudiobookModel.unknownTitle, author: audiobook.author, unit: ChapterNotes.unit(of: audiobook)
        )
    }
}

/// Who writes the chapter notes and the recap made of them.
protocol RecapMind: Sendable {
    typealias SoFar = @MainActor @Sendable (String) -> Void

    var writer: ChapterNoteModel.Writer { get }
    /// Raised when it would write better notes, so chapters that failed are tried again.
    var version: Int { get }

    /// What happens in a chapter, in two or three sentences, from the words the device recognised in it.
    func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String
    /// What to read before the audiobook goes on, about half a minute of it. `notes` are the oldest first.
    /// `goesOn` when what comes after them is told next. `soFar` gets all there is each time more is written.
    func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String
    /// Anything else made of the notes: `request` says in what form. Its lines are left as they were written.
    func answer(_ request: String, soFar: SoFar?) async throws -> String
    /// How many characters of notes it reads at once.
    var room: Int { get }
    /// How many characters of the audiobook's own text it reads at once, for a summary. 0 when a chapter would not fit.
    var textRoom: Int { get }
    /// The listener is about to ask for something.
    func warmUp()
}

extension RecapMind {
    var textRoom: Int { 0 }
    func warmUp() {}
}

/// Why there is no note or no recap.
enum RecapFailure: Error, Equatable {
    /// Nobody can write on this device, or not yet.
    case unavailable
    /// Too much was asked for now: the same thing may work in a while.
    case later
    /// This text will not do: refused, unreadable, or silence.
    case unwritable
    /// The audio is not on this device, or its language cannot be recognised here.
    case unheard
    /// The listener's ChatGPT: see `ChatGPTFailure`.
    case signedOut, limitReached, notEligible

    /// Whether trying again soon could help. A chapter that failed otherwise says so in its note.
    var isPassing: Bool { self != .unwritable }

    var message: String {
        switch self {
        case .unavailable:
            NSLocalizedString(
                "Summaries need Apple Intelligence, turned on in the Settings app.",
                comment: "Recap: why none can be written"
            )
        case .later:
            NSLocalizedString("The summary could not be written just now. Try again in a while.", comment: "Recap: why none can be written")
        case .unwritable:
            NSLocalizedString("The summary of this passage could not be written.", comment: "Recap: why none can be written")
        case .unheard:
            NSLocalizedString(
                "The audio has to be on this device, in a language it can write down.",
                comment: "Recap: why none can be written"
            )
        case .signedOut: ChatGPTFailure.signedOut.message
        case .limitReached: ChatGPTFailure.limitReached.message
        case .notEligible: ChatGPTFailure.notEligible.message
        }
    }
}
