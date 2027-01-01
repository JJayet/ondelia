import Foundation
@testable import Isora
import LibraryModels
import SwiftData

/// Who is put to the test. Nobody, unless it is asked for: it takes minutes, and part of a plan with ChatGPT.
///
///     TEST_RUNNER_MODEL_QUALITY=device xcodebuild test … -only-testing:OndeliaTests/RecapQualityTests \
///         -only-testing:OndeliaTests/LibrarianQualityTests
///
/// `device` needs Apple Intelligence on the Mac that runs the simulator. `chatgpt` needs the app of that simulator to be
/// signed in, with ChatGPT chosen for the summaries and the Librarian.
enum QualityModel: String {
    case device, chatgpt

    static var asked: QualityModel? {
        ProcessInfo.processInfo.environment["MODEL_QUALITY"].flatMap { QualityModel(rawValue: $0.lowercased()) }
    }

    var recap: any RecapMind {
        switch self {
        case .device: DeviceRecapMind(language: "English")
        case .chatgpt: ChatGPTRecapMind(language: "English")
        }
    }

    var librarian: any LibrarianMind {
        switch self {
        case .device: DeviceLibrarian(language: "English")
        case .chatgpt: ChatGPTLibrarian(language: "English")
        }
    }
}

/// What a text has to say, and what it must not.
struct QualityCheck {
    /// One of each group, at least.
    var says: [[String]] = []
    var never: [String] = []
    var words = 0...Int.max

    /// What is wrong with `text`, in words. Empty when nothing is.
    func faults(in text: String) -> [String] {
        let told = text.lowercased().replacingOccurrences(of: "’", with: "'")
        let count = text.split(whereSeparator: \.isWhitespace).count
        return says.filter { !$0.contains(where: told.contains) }.map { "does not say \($0.joined(separator: " or "))" }
            + never.filter(told.contains).map { "says “\($0)”" }
            + (words.contains(count) ? [] : ["is \(count) words long"])
    }

    /// Ways to say that it is not told.
    static let unknown = ["nothing", "not ", "n't", "no one", "nobody", "unknown", "never", "unclear", "no mention"]
}

/// An audiobook that was heard, and its notes, away from the listener's own.
@MainActor
final class QualityStage {
    let notes: ChapterNotes
    let audiobook: AudiobookModel
    private let controller = SwiftDataController.inMemory()

    init(
        title: String, author: String, passages: [(text: String, range: Range<TimeInterval>)], chapters: Int,
        position: TimeInterval, mind: any RecapMind
    ) {
        notes = ChapterNotes(store: controller, files: URL.temporaryDirectory.appending(path: "quality-\(UUID().uuidString)"))
        audiobook = AudiobookModel(title: title, author: author, duration: Double(chapters) * 600)
        controller.context.insert(audiobook)
        audiobook.chapters = (0..<chapters).map {
            ChapterModel(title: "Chapter \($0 + 1)", chapterNumber: Int16($0), startTime: Double($0) * 600, endTime: Double($0 + 1) * 600)
        }
        audiobook.currentPosition = position
        audiobook.lastPlayed = Date(timeIntervalSinceNow: -12 * 24 * 3600)
        let said = passages.map { passage in
            let words = passage.text.split(whereSeparator: \.isWhitespace)
            let pace = (passage.range.upperBound - passage.range.lowerBound) / Double(words.count + 1)
            return (range: passage.range, words: words.enumerated().map { index, word in
                let start = passage.range.lowerBound + Double(index) * pace
                return TranscriptionSegment(text: " \(word)", start: start, end: start + pace)
            })
        }
        for passage in said { HeardWords(of: audiobook.id, in: notes.files).keep(passage.words, of: passage.range, in: "en") }
        notes.isOn = { true }
        notes.isInBackground = { false }
        notes.audio = { RecapAudio(audiobookID: $0.id, url: URL(filePath: "/dev/null"), duration: $0.duration, language: nil) }
        notes.openEar = { _, _ in
            { range in
                said.flatMap(\.words).filter { $0.start >= range.lowerBound && $0.end <= range.upperBound }
                    .map(\.text).joined().trimmingCharacters(in: .whitespaces)
            }
        }
        notes.mind = { mind }
    }

    static func story(told mind: any RecapMind) -> QualityStage {
        QualityStage(
            title: QualityStory.title, author: QualityStory.author, passages: QualityStory.passages, chapters: 8,
            position: QualityStory.position, mind: mind
        )
    }

    static func classic(told mind: any RecapMind) -> QualityStage {
        QualityStage(
            title: QualityClassic.title, author: QualityClassic.author, passages: QualityClassic.passages, chapters: 47,
            position: QualityClassic.position, mind: mind
        )
    }

    /// There is nothing to judge: it took too long, or failed.
    enum Unfinished: Error { case notes, answer(to: String) }

    /// The notes, then who is in them and what they leave open. A model takes a few seconds for each.
    func prepare(within minutes: Double = 10) async throws {
        notes.prepare(audiobook)
        for _ in 0..<Int(minutes * 1200) where notes.isWriting(about: audiobook.id) { try await Task.sleep(for: .milliseconds(50)) }
        guard !notes.isWriting(about: audiobook.id) else {
            notes.stop(about: audiobook.id)
            throw Unfinished.notes
        }
    }

    /// The answers to `questions`, one for each, asked after the one before.
    func answers(to questions: [String], within minutes: Double = 2) async throws -> [RecapAnswer] {
        let talk = RecapQuestions(about: audiobook, notes: notes)
        var answers: [RecapAnswer] = []
        for question in questions {
            talk.ask(question)
            for _ in 0..<Int(minutes * 1200) where talk.isBusy { try await Task.sleep(for: .milliseconds(50)) }
            guard !talk.isBusy, case .answered(let answer) = talk.turns.last?.state else {
                talk.stop()
                throw Unfinished.answer(to: question)
            }
            answers.append(answer)
        }
        return answers
    }

    var told: [String] {
        notes.notes(for: audiobook.id).sorted { $0.range.lowerBound < $1.range.lowerBound }.map(\.text)
    }
}
