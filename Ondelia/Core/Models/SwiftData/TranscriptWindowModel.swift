import Foundation
import SwiftData

/// The transcript of one window of one track: text plus the per-word timing blob.
///
/// Keyed by the book's id, the track index and the window's track-local bounds, with no
/// relationship to the book: devices on an earlier version write rows without one, and iCloud
/// brings them here. `AudiobookManager` deletes a book's windows with the book.
/// CloudKit-compatible: defaults on all.
@Model
final class TranscriptWindowModel {
    #Index<TranscriptWindowModel>([\.audiobookID])

    var id: UUID = UUID()
    var audiobookID: UUID = UUID()
    var trackIndex: Int16 = 0
    /// Track-local seconds.
    var windowStart: Double = 0
    var windowEnd: Double = 0
    var text: String = ""
    var language: String?
    var engine: String?
    var segmentsData: Data?
    var dateCreated: Date = Date()

    init(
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
