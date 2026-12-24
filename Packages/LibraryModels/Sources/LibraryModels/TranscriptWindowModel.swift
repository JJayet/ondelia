import Foundation
import SwiftData

/// The transcript of one window of one track: text plus the per-word timing blob.
///
/// Keyed by the book's id, the track index and the window's track-local bounds, with no
/// relationship to the book: devices on an earlier version write rows without one, and iCloud
/// brings them here. `AudiobookManager` deletes a book's windows with the book.
/// CloudKit-compatible: defaults on all.
@Model
public final class TranscriptWindowModel {
    #Index<TranscriptWindowModel>([\.audiobookID])

    public var id: UUID = UUID()
    public var audiobookID: UUID = UUID()
    public var trackIndex: Int16 = 0
    /// Track-local seconds.
    public var windowStart: Double = 0
    public var windowEnd: Double = 0
    public var text: String = ""
    public var language: String?
    public var engine: String?
    public var segmentsData: Data?
    public var dateCreated: Date = Date()

    public init(
        audiobookID: UUID,
        trackIndex: Int16,
        windowStart: Double,
        windowEnd: Double,
        text: String,
        language: String?,
        engine: String?,
        segmentsData: Data?
    ) {
        self.audiobookID = audiobookID
        self.trackIndex = trackIndex
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.text = text
        self.language = language
        self.engine = engine
        self.segmentsData = segmentsData
    }
}
