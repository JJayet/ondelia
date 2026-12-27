import Foundation

/// What was heard of an audiobook, written down in blocks of five minutes until their chapter has its note.
///
/// In blocks, several are heard at once, and nothing is heard twice when the work stops short. They are files in
/// the caches of this device: the system may drop them, and they are then heard again.
struct HeardWords: Sendable {
    typealias Recogniser = @MainActor (Range<TimeInterval>) async throws -> String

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
        var texts = blocks.map { try? String(contentsOf: file(of: $0, in: language), encoding: .utf8) }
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
        let text = try await recognise(block)
        keep(text, of: block, in: language)
        return text
    }

    // MARK: - Files

    /// The start comes first in the name: `drop` reads it.
    private func file(of block: Range<TimeInterval>, in language: String) -> URL {
        folder.appending(path: "\(Int(block.lowerBound))-\(Int(block.upperBound))-\(language).txt")
    }

    private func keep(_ text: String, of block: Range<TimeInterval>, in language: String) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try text.write(to: file(of: block, in: language), atomically: true, encoding: .utf8)
        } catch {
            Log.transcription.error("The words heard were not kept: \(error.localizedDescription)")
        }
    }

    /// A note was made of what is in `range`.
    func drop(_ range: Range<TimeInterval>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            guard let start = file.lastPathComponent.split(separator: "-").first.flatMap({ Int($0) }),
                  (Int(range.lowerBound)..<Int(range.upperBound)).contains(start) else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    func forget() { try? FileManager.default.removeItem(at: folder) }
}
