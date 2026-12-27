import Foundation
import FoundationModels
import LibraryModels

/// Apple's model, on this device. It reads a chapter in pieces, for lack of room, then makes one note of
/// what it kept of each.
struct DeviceRecapMind: RecapMind {
    let writer = ChapterNoteModel.Writer.device
    /// 2: on iOS 27, a chapter was marked as failed when the system only wanted it to wait.
    let version = 2
    /// What it writes in: the language of the app, named in English for the model.
    let language: String

    init(language: String = DeviceLibrarian.displayLanguage) { self.language = language }

    /// In characters: about half of the tokens the model has for everything, 4,096 or 8,192 of them.
    static var pieceLength: Int { SystemLanguageModel.default.contextSize >= 8_192 ? 12_000 : 6_000 }

    static var isAvailable: Bool { DeviceLibrarian.unavailability == nil }

    /// Novels have murders in them. These guardrails are the ones meant for text the listener brings, and
    /// only work for plain answers.
    private var model: SystemLanguageModel { SystemLanguageModel(guardrails: .permissiveContentTransformations) }

    func note(on transcript: String, of chapter: RecapChapter, in book: RecapBook) async throws -> String {
        let pieces = RecapText.pieces(of: transcript, limit: Self.pieceLength)
        var parts: [String] = []
        for piece in pieces { parts.append(try await summary(of: piece, in: book)) }
        guard parts.count > 1 else { return parts.first ?? "" }
        return try await ask(
            "These notes follow one chapter of \(book.line), in order:\n\n\(parts.joined(separator: "\n"))\n\n"
                + "Write what happens in the chapter as a whole: two or three short sentences, 45 words at most."
        )
    }

    /// Halved when it does not fit: some languages take twice the room of others.
    private func summary(of piece: String, in book: RecapBook) async throws -> String {
        do {
            return try await ask(
                "This is part of a chapter of \(book.line), as a machine heard it:\n\n\(piece)\n\n"
                    + "Write what happens in it: two short sentences, 40 words at most."
            )
        } catch where DeviceModelFailure(error) == .tooLong && piece.count > 1_000 {
            let halves = RecapText.pieces(of: piece, limit: piece.count / 2 + 1)
            var parts: [String] = []
            for half in halves { parts.append(try await summary(of: half, in: book)) }
            return parts.joined(separator: " ")
        }
    }

    func recap(of notes: [String], in book: RecapBook, goesOn: Bool, soFar: @escaping SoFar) async throws -> String {
        try await ask(question(about: notes, in: book, goesOn: goesOn), soFar: soFar)
    }

    var room: Int { Self.pieceLength }

    /// Loading the model takes a second the first time.
    func warmUp() { if Self.isAvailable { LanguageModelSession(model: model).prewarm() } }

    func answer(_ request: String, soFar: SoFar?) async throws -> String {
        try await write(request, as: """
            Tell only what the notes you are given tell. Name people as they do. Add nothing you may know from elsewhere, \
            and never guess or hint at what comes next. Present tense, plain short sentences, no opinion, no introduction, \
            no Markdown. Write in \(language), whatever the language of the notes, in exactly the form asked.
            """, soFar: soFar)
    }

    private func ask(_ prompt: String, soFar: SoFar? = nil) async throws -> String {
        RecapText.tidy(try await write(prompt, as: """
            Tell what the text tells: who does what, where, and what changes. Name people as the text does. In a book that \
            tells no story, give its main ideas. Add nothing you may know from elsewhere, and never guess what comes next. \
            Present tense, plain short sentences, no opinion, no introduction, no title, no list, no Markdown. \
            Write in \(language), whatever the language of the text.
            """, soFar: soFar))
    }

    private func write(_ prompt: String, as rules: String, soFar: SoFar?) async throws -> String {
        guard Self.isAvailable else { throw RecapFailure.unavailable }
        // A session of its own each time: what came before would only take room.
        let session = LanguageModelSession(model: model, instructions: """
            You keep notes for someone who listens to audiobooks, so they find the thread again. \(rules)
            """)
        do {
            var written = ""
            for try await part in session.streamResponse(to: "\(prompt)\n\nWrite in \(language).") {
                written = part.content
                await soFar?(written)
            }
            try Task.checkCancellation()
            guard written.contains(where: \.isLetter) else { throw RecapFailure.unwritable }
            return written
        } catch {
            switch DeviceModelFailure(error) {
            case nil, .tooLong: throw error
            case .later: throw RecapFailure.later
            case .unavailable: throw RecapFailure.unavailable
            default:
                Log.transcription.error("The on-device model wrote no summary: \(error.localizedDescription)")
                throw RecapFailure.unwritable
            }
        }
    }
}
