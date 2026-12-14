import Foundation
import SwiftData

/// A stretch of an audiobook's timeline that is opening or closing credits.
///
/// Keyed by the audiobook's id rather than hung on a chapter: credits can sit inside a chapter,
/// and the model classes are shared between schema versions, so `ChapterModel` cannot gain a
/// column (see `TranscriptWindowModel`). `AudiobookManager` deletes an audiobook's spans with
/// it. Synced, so a span found or marked on one device is skipped on all. CloudKit-compatible:
/// defaults on all.
@Model
final class CreditsSpanModel {
    var id: UUID = UUID()
    var audiobookID: UUID = UUID()
    /// Seconds on the audiobook's whole timeline.
    var start: Double = 0
    var end: Double = 0
    /// A `CreditsSpan.Kind` raw value: SwiftData with CloudKit stores plain values best.
    var kind: String = ""
    /// A `CreditsSpan.Source` raw value.
    var source: String = ""
    /// How sure the detector was, 0 to 1. A span the listener marked is 1.
    var confidence: Double = 1
    /// The listener said this is not credits. Kept, so detection does not bring it back.
    var isDismissed: Bool = false
    /// The detector that found it, so a better one can replace its own findings. 0 for a
    /// span the listener marked.
    var detectorVersion: Int = 0
    var dateCreated: Date = Date()

    init(
        audiobookID: UUID,
        start: Double,
        end: Double,
        kind: CreditsSpan.Kind,
        source: CreditsSpan.Source,
        confidence: Double = 1,
        detectorVersion: Int = 0
    ) {
        self.audiobookID = audiobookID
        self.start = start
        self.end = end
        self.kind = kind.rawValue
        self.source = source.rawValue
        self.confidence = confidence
        self.detectorVersion = detectorVersion
    }
}
