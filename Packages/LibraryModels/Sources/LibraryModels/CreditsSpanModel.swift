import Foundation
import SwiftData

/// A stretch of an audiobook's timeline that is opening or closing credits.
///
/// Keyed by the audiobook's id rather than hung on a chapter: credits can sit inside a chapter.
/// `AudiobookManager` deletes an audiobook's spans with
/// it. Synced, so a span found or marked on one device is skipped on all. CloudKit-compatible:
/// defaults on all.
@Model
public final class CreditsSpanModel {
    #Index<CreditsSpanModel>([\.audiobookID])

    public var id: UUID = UUID()
    public var audiobookID: UUID = UUID()
    /// Seconds on the audiobook's whole timeline.
    public var start: Double = 0
    public var end: Double = 0
    /// A `CreditsSpan.Kind` raw value: SwiftData with CloudKit stores plain values best.
    public var kind: String = ""
    /// A `CreditsSpan.Source` raw value.
    public var source: String = ""
    /// How sure the detector was, 0 to 1. A span the listener marked is 1.
    public var confidence: Double = 1
    /// The listener said this is not credits. Kept, so detection does not bring it back.
    public var isDismissed: Bool = false
    /// The detector that found it, so a better one can replace its own findings. 0 for a
    /// span the listener marked.
    public var detectorVersion: Int = 0
    public var dateCreated: Date = Date()

    public init(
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
