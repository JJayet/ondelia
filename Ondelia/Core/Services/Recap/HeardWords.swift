import Foundation

/// What was heard of an audiobook, each word with its time, in blocks of five minutes: for the notes, the questions
/// about the story and the transcript, whichever asks first.
///
/// In blocks, several are heard at once, and nothing is heard twice when the work stops short. They are files in
/// the caches of this device: the system may drop them, and they are then heard again.
struct HeardWords: Sendable {
    typealias Recogniser = @MainActor (Range<TimeInterval>) async throws -> [TranscriptionSegment]

    static let block: TimeInterval = 5 * 60

    private let folder: URL

    init(of audiobookID: UUID, in files: URL = ChapterNotes.folder) {
        folder = files.appending(path: audiobookID.uuidString, directoryHint: .isDirectory)
    }

    static func blocks(of range: Range<TimeInterval>) -> [Range<TimeInterval>] {
        var blocks: [Range<TimeInterval>] = []
        var start = range.lowerBound
        while start < range.upperBound {
            // A few seconds left at the end are not worth a block of their own.
            let end = range.upperBound - start < block + 10 ? range.upperBound : start + block
            blocks.append(start..<end)
            start = end
        }
        return blocks
    }

    /// Half an hour at most each, made of whole blocks.
    static func parts(of range: Range<TimeInterval>) -> [Range<TimeInterval>] {
        let blocks = blocks(of: range)
        return stride(from: 0, to: blocks.count, by: 6).map {
            blocks[$0].lowerBound..<blocks[min($0 + 5, blocks.count - 1)].upperBound
        }
    }

    /// The words of `range`: those of the blocks kept, and the others recognised, `width` at a time.
    @MainActor
    func hear(
        _ range: Range<TimeInterval>, in language: String, atOnce width: Int, with recognise: @escaping Recogniser
    ) async throws -> String {
        let blocks = Self.blocks(of: range)
        var texts = blocks.map { words(in: $0, language: language)?.text }
        let missing = blocks.indices.filter { texts[$0] == nil }

        try await withThrowingTaskGroup(of: (Int, String?).self) { group in
            for (place, index) in missing.enumerated() {
                if place >= width, let (done, text) = try await group.next() { texts[done] = text }
                group.addTask {
                    do {
                        return (index, try await words(of: blocks[index], in: language, with: recognise))
                    } catch {
                        guard width > 1, !(error is CancellationError) else { throw error }
                        // Perhaps too many at once for this device: it gets another try, alone.
                        return (index, nil)
                    }
                }
            }
            for try await (done, text) in group { texts[done] = text }
        }
        for index in missing where texts[index] == nil {
            try Task.checkCancellation()
            texts[index] = try await words(of: blocks[index], in: language, with: recognise)
        }
        return texts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")
    }

    @MainActor
    private func words(
        of block: Range<TimeInterval>, in language: String, with recognise: Recogniser
    ) async throws -> String {
        let words = try await recognise(block)
        keep(words, of: block, in: language)
        return words.text
    }

    // MARK: - Files

    /// What was heard at one time.
    typealias Kept = (range: Range<TimeInterval>, language: String, file: URL)

    /// The words of `range` when all of it was heard, whatever it was cut in. Whoever asks for many gives what is
    /// `kept`, listed once.
    func words(in range: Range<TimeInterval>, language: String, among kept: [Kept]? = nil) -> [TranscriptionSegment]? {
        let kept = (kept ?? self.kept()).filter { $0.language == language }
        var words: [TranscriptionSegment] = []
        var reached = range.lowerBound
        // Less than a second is not worth hearing.
        while reached < range.upperBound - 1 {
            guard let next = kept.filter({ $0.range.lowerBound <= reached + 1 && $0.range.upperBound > reached + 1 })
                .max(by: { $0.range.upperBound < $1.range.upperBound }),
                let data = try? Data(contentsOf: next.file),
                let heard = try? JSONDecoder().decode([TranscriptionSegment].self, from: data) else { return nil }
            let end = min(next.range.upperBound, range.upperBound)
            words += heard.filter { $0.start >= reached && $0.start < end }
            reached = next.range.upperBound
        }
        return words
    }

    /// The language it was last heard in.
    var language: String? {
        func date(_ file: URL) -> Date {
            (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return kept().max { date($0.file) < date($1.file) }?.language
    }

    /// `words` are on the audiobook's timeline.
    func keep(_ words: [TranscriptionSegment], of range: Range<TimeInterval>, in language: String) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "\(Self.name(range.lowerBound))-\(Self.name(range.upperBound))-\(language).json")
            try JSONEncoder().encode(words).write(to: file, options: .atomic)
        } catch {
            Log.transcription.error("The words heard were not kept: \(error.localizedDescription)")
        }
    }

    /// In milliseconds.
    private static func name(_ time: TimeInterval) -> Int { Int((time * 1_000).rounded()) }

    func kept() -> [Kept] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            let parts = file.deletingPathExtension().lastPathComponent.split(separator: "-", maxSplits: 2)
            guard parts.count == 3, let start = Double(parts[0]), let end = Double(parts[1]), start < end else { return nil }
            return (start / 1_000..<end / 1_000, String(parts[2]), file)
        }
    }

    func forget() { try? FileManager.default.removeItem(at: folder) }

    /// Of every audiobook.
    static func forgetAll(in files: URL = ChapterNotes.folder) {
        let folders = (try? FileManager.default.contentsOfDirectory(at: files, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        for folder in folders where folder.hasDirectoryPath { try? FileManager.default.removeItem(at: folder) }
    }
}
