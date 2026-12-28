import Foundation
import SwiftData

/// What happened in one chapter the listener heard, in a few lines: what a recap is made of.
///
/// Synced, so a second device does not write it again. Keyed by the audiobook's id and the chapter's
/// place on the timeline, for the reason on `TranscriptWindowModel`: chapters can be replaced, and
/// their ids with them. CloudKit-compatible: defaults on all.
@Model
public final class ChapterNoteModel {
    #Index<ChapterNoteModel>([\.audiobookID])

    /// Who wrote it.
    public enum Writer: String, Sendable {
        case device, chatGPT
    }

    public var id: UUID = UUID()
    public var audiobookID: UUID = UUID()
    /// Seconds on the audiobook's timeline.
    public var start: Double = 0
    public var end: Double = 0
    /// Empty when it could not be written: said as it is, never filled in.
    public var text: String = ""
    /// The language it is written in, as a locale identifier.
    public var language: String?
    /// A `Writer` raw value.
    public var writer: String = ""
    public var writerVersion: Int = 0
    public var writtenAt: Date = Date()

    public init(
        audiobookID: UUID, start: Double, end: Double, text: String, language: String?, writer: Writer, writerVersion: Int
    ) {
        self.audiobookID = audiobookID
        self.start = start
        self.end = end
        self.text = text
        self.language = language
        self.writer = writer.rawValue
        self.writerVersion = writerVersion
    }
}
