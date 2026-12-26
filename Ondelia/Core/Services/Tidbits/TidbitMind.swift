import Foundation
import FoundationModels

/// What a model is asked to look for in an article.
enum TidbitTopic: Equatable, Sendable {
    case book(String)
    case writing(book: String, author: String)
    case name(of: String)
    case past(of: String)
    case person(String)

    /// The most lines worth having.
    var limit: Int {
        switch self {
        case .book: 6
        case .person: 3
        case .past: 2
        case .writing, .name: 1
        }
    }

    fileprivate var request: String {
        switch self {
        case .book(let title):
            """
            what is surprising about how the book "\(title)" came to be: what it was inspired by, what its title means, how \
            it was written, published, first received. Not its prizes, its sales, or a description of the book
            """
        case .writing(let book, let author): "what was going on for \(author) while writing \"\(book)\""
        case .name(let name): "where the name of the character \(name) comes from, or what it means"
        case .past(let name):
            "who the character \(name) really is, or who the author first meant them to be and why that changed"
        case .person(let name): "what is worth knowing about \(name): where they come from, what they are known for"
        }
    }

    /// The only one a listener reads once they know the end.
    fileprivate var maySpoil: Bool { if case .past = self { true } else { false } }
}

/// Who picks the lines worth telling in an article, shortens them, and puts them in the listener's language.
/// It is only ever shown numbered sentences, and has to say which ones each line comes from.
struct TidbitMind: Sendable {
    /// Instructions, then the sentences.
    typealias Ask = @Sendable (String, String) async throws -> String

    /// It cannot answer now: what is missing can be looked for again.
    struct Later: Error {}

    let writer: Tidbits.Writer
    /// How many characters it reads at once, and how many times it is worth asking.
    let room: Int
    let rounds: Int
    /// Named in English: "French".
    let language: String
    let ask: Ask

    /// The lines of `article` worth telling. None when there are none, or when nothing it wrote holds.
    func lines(
        on topic: TidbitTopic, in sentences: [String], of article: Tidbits.Article, screen: String, known: [String]
    ) async throws -> [Tidbits.Line] {
        var lines: [Tidbits.Line] = []
        var used: Set<Int> = []
        for piece in pieces(of: sentences).prefix(rounds) where lines.count < topic.limit {
            let answer = try await ask(
                instructions(for: topic),
                piece.map { "[\($0 + 1)] \(sentences[$0])" }.joined(separator: "\n") + "\n\nWrite in \(language), in the format given."
            )
            try Task.checkCancellation()
            for pick in TidbitPick.all(in: answer) where lines.count < topic.limit {
                let numbers = pick.numbers.map { $0 - 1 }
                guard !numbers.isEmpty, numbers.allSatisfy(piece.contains), used.isDisjoint(with: numbers) else { continue }
                let isTranslated = article.language != screen
                guard pick.holds(to: numbers.map { sentences[$0] }, known: known, isTranslated: isTranslated) else { continue }
                used.formUnion(numbers)
                lines.append(Tidbits.Line(text: pick.text, source: .article(article), translator: isTranslated ? writer : nil))
            }
        }
        return lines
    }

    /// The numbers of the sentences to show together.
    private func pieces(of sentences: [String]) -> [[Int]] {
        var pieces: [[Int]] = []
        var length = 0
        for (index, sentence) in sentences.enumerated() {
            if pieces.isEmpty || length + sentence.count > room {
                pieces.append([])
                length = 0
            }
            pieces[pieces.count - 1].append(index)
            length += sentence.count
        }
        return pieces
    }

    private func instructions(for topic: TidbitTopic) -> String {
        """
        You pick true things out of a Wikipedia article for someone who is listening to an audiobook. You are given \
        numbered sentences of the article, and look for \(topic.request).
        Say only what the sentences say. You may know more: leave it out. If nothing in them is worth telling, answer NONE.
        \(topic.maySpoil
            ? "The listener has finished the book."
            : "The listener has not finished the book: leave out anything that happens in the story, and never hint at it.")
        At most \(topic.limit == 1 ? "one line" : "\(min(topic.limit, 4)) lines, each about something else"). Each is one or \
        two short sentences, 35 words at most, that make sense alone: name who and what they are about. Plain words, no \
        opinion, no Markdown. Write in \(language), whatever the language of the article.
        FORMAT, one per line: the numbers of the sentences it comes from, a bar, then the text. For example:
        4, 5 | The text.
        """
    }
}

/// One line as a model wrote it, and where it says it found it.
struct TidbitPick: Equatable {
    let numbers: [Int]
    let text: String

    static func all(in answer: String) -> [TidbitPick] {
        answer.components(separatedBy: .newlines).compactMap { line in
            guard let match = line.firstMatch(of: /^[\s\-•*]*\[?(\d+(?:[\s,;&\[\]]+\d+)*)\]?\s*\|\s*(.+)$/) else { return nil }
            let numbers = match.output.1.split { !$0.isNumber }.compactMap { Int($0) }
            let text = RecapText.tidy(String(match.output.2))
                // "80 000" is never cut at the end of a line.
                .replacing(/(\d) (?=\d{3}(?!\d))/) { "\($0.output.1)\u{202F}" }
            return text.isEmpty ? nil : TidbitPick(numbers: numbers, text: text)
        }
    }

    /// Whether what can be checked in the text is in the sentences: every number, and in the same language
    /// every name and most of the words. A model that adds what it remembers is caught by one or the other.
    func holds(to sentences: [String], known: [String], isTranslated: Bool) -> Bool {
        guard numbers.count <= 4, (20...320).contains(text.count) else { return false }
        let source = sentences.joined(separator: " ")
        guard Self.figures(in: text).isSubset(of: Self.figures(in: ([source] + known).joined(separator: " "))) else { return false }
        guard !isTranslated else { return true }
        let words = Set(TitleKey.words(in: source))
        let allowed = words.union(known.flatMap { TitleKey.words(in: $0) })
        let names = Set(RecapNames.capitalized(in: text).flatMap { TitleKey.words(in: $0) })
        guard names.isSubset(of: allowed) else { return false }
        let told = Set(TitleKey.words(in: text).filter { $0.count > 3 })
        return told.isEmpty || Double(told.intersection(allowed).count) >= 0.5 * Double(told.count)
    }

    private static func figures(in text: String) -> Set<Substring> {
        Set(text.split { !($0.isASCII && $0.isNumber) })
    }
}

// MARK: - Who it can be

extension TidbitMind {
    /// The listener's ChatGPT when it answers for the Librarian, whose consent covers their titles; else the
    /// model of this device; else nobody.
    @MainActor
    static var current: TidbitMind? {
        if ChatGPTAccount.shared.answers(for: .librarian) { return .chatGPT() }
        return DeviceLibrarian.unavailability == nil ? .device() : nil
    }

    static func chatGPT(
        language: String = DeviceLibrarian.displayLanguage,
        ask: @escaping ChatGPTLibrarian.Ask = { try await ChatGPTAccount.shared.answer($0, for: .librarian) }
    ) -> TidbitMind {
        TidbitMind(writer: .chatGPT, room: 40_000, rounds: 1, language: language) { instructions, prompt in
            do {
                return try await ask(ChatGPTAPI.Question(instructions: instructions, messages: [.init(role: .user, text: prompt)]))
            } catch ChatGPTFailure.refused {
                return ""
            } catch is ChatGPTFailure {
                throw Later()
            }
        }
    }

    static func device(language: String = DeviceLibrarian.displayLanguage) -> TidbitMind {
        TidbitMind(writer: .device, room: 4_500, rounds: 3, language: language) { instructions, prompt in
            // Articles about novels have murders in them too: the guardrails for text brought to the model.
            let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
            do {
                return try await LanguageModelSession(model: model, instructions: instructions).respond(to: prompt).content
            } catch let error as LanguageModelSession.GenerationError {
                switch error {
                case .rateLimited, .concurrentRequests, .assetsUnavailable: throw Later()
                default:
                    // This piece will not do; another may.
                    Log.tidbits.error("The on-device model picked nothing: \(error.localizedDescription)")
                    return ""
                }
            }
        }
    }
}
