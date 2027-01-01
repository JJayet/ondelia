import Foundation
import LibraryModels
import Observation
import SwiftUI

/// An answer about the story, the chapter it comes from, and where in it.
struct RecapAnswer: Equatable, Sendable {
    var text: String
    var chapter: Int?
    /// There is a note on that chapter to see. The one under way has none yet.
    var isNoted = true
    /// The passage it comes from, to listen to again.
    var start: TimeInterval?

    /// The number in brackets at the end, "[12]", counts only when the listener heard that chapter, whole or not.
    /// `noted` are those with a note: all of them unless said otherwise.
    init(_ written: String, heard: [Int], noted: [Int]? = nil, isWhole: Bool = true) {
        let tidied = RecapText.tidy(written)
        let number = tidied.matches(of: /\[(\d+)\]/).last.flatMap { Int($0.1) }
        chapter = number.flatMap { heard.contains($0) ? $0 : nil }
        isNoted = chapter.flatMap { noted?.contains($0) } ?? true
        let bare = tidied.replacing(/\s*\[[^\]]*\]/, with: "")
        // A bracket that is being written.
        text = (isWhole ? bare : String(bare.prefix { $0 != "[" })).trimmingCharacters(in: .whitespaces)
    }
}

/// The questions asked about one audiobook, for as long as its page is open.
@MainActor
@Observable
final class RecapQuestions: Identifiable {
    struct Turn: Identifiable, Equatable {
        enum State: Equatable {
            case waiting
            case answered(RecapAnswer)
            case failed(RecapFailure)
        }

        let id = UUID()
        let question: String
        var state = State.waiting
    }

    /// The longest question there can be.
    static let limit = 300
    /// How many answers back the next question may refer to.
    private static let remembered = 3

    private(set) var turns: [Turn] = []
    private let audiobook: AudiobookModel
    @ObservationIgnored private let notes: ChapterNotes
    /// For VoiceOver: nothing else says that the answer is there.
    @ObservationIgnored private let announce: @MainActor (String) -> Void
    @ObservationIgnored private var asking: Task<Void, Never>?

    init(
        about audiobook: AudiobookModel, notes: ChapterNotes = .shared,
        announce: @escaping @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    ) {
        (self.audiobook, self.notes, self.announce) = (audiobook, notes, announce)
    }

    var isBusy: Bool { turns.last?.state == .waiting || asking != nil }

    func ask(_ question: String) {
        let question = String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.limit))
        guard !question.isEmpty, !isBusy else { return }
        turns.removeAll { if case .failed = $0.state { true } else { false } }
        // What was said in distress is not repeated to a model either.
        let before = turns.filter { !Distress.isVoiced(in: $0.question) }.suffix(Self.remembered)
            .compactMap { turn -> (question: String, answer: String)? in
                guard case .answered(let answer) = turn.state else { return nil }
                return (turn.question, answer.text)
            }
        let turn = Turn(question: question)
        turns.append(turn)
        // Nobody else is told, and no model answers it.
        if Distress.isVoiced(in: question) {
            settle(.answered(RecapAnswer(Distress.answer(), heard: [])), for: turn.id)
            return
        }
        let id = audiobook.id
        let task = Task {
            defer {
                // The page may have been opened again meanwhile, and another question asked.
                if notes.asking[id] == asking { notes.asking[id] = nil }
                asking = nil
            }
            do {
                settle(.answered(try await answer(question, after: before, in: turn.id)), for: turn.id)
            } catch {
                settle(.failed(error as? RecapFailure ?? .unwritable), for: turn.id)
            }
        }
        (asking, notes.asking[id]) = (task, task)
    }

    /// The page is gone.
    func stop() { asking?.cancel() }

    private func answer(
        _ question: String, after before: [(question: String, answer: String)], in turn: UUID
    ) async throws -> RecapAnswer {
        guard let mind = notes.mind() else { throw RecapFailure.unavailable }
        let fixes = notes.fixes(for: audiobook.id)
        let known = RecapPlan.written(ChapterNotes.heard(in: audiobook), in: notes.notes(for: audiobook.id)).map {
            (number: $0.number, text: fixes.applied(to: $0.text))
        }
        let noted = known.map(\.number)
        // "And then?" is about what was just said.
        let subject = ([question] + before.suffix(1).flatMap { [$0.question, $0.answer] }).joined(separator: " ")
        let passages = await notes.passages(about: subject, in: audiobook, notes: known, room: mind.room / 2)
        try checkWanted()
        let heard = noted + passages.map(\.chapter)
        let request = mind.answer(to: question, before: before, from: known, passages: passages, in: RecapBook(of: audiobook))
        let text = try await mind.answer(request) { [weak self] text in
            let answer = RecapAnswer(text, heard: heard, noted: noted, isWhole: false)
            if !answer.text.isEmpty, !Task.isCancelled { self?.set(.answered(answer), for: turn) }
        }
        var answer = RecapAnswer(text, heard: heard, noted: noted)
        guard !answer.text.isEmpty else { throw RecapFailure.unwritable }
        if let chapter = answer.chapter {
            answer.start = await notes.place(of: "\(answer.text) \(question)", in: chapter, of: audiobook)
        }
        try checkWanted()
        return answer
    }

    /// The page may be gone, or summaries turned off, here or on another device.
    private func checkWanted() throws {
        try Task.checkCancellation()
        guard notes.isOn() else { throw RecapFailure.unavailable }
    }

    /// Nothing more comes for this one.
    private func settle(_ state: Turn.State, for id: UUID) {
        set(state, for: id)
        guard !Task.isCancelled else { return }
        switch state {
        case .waiting: break
        case .answered(let answer): announce(answer.text)
        case .failed(let failure): announce(failure.message)
        }
    }

    private func set(_ state: Turn.State, for id: UUID) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[index].state = state
    }
}
