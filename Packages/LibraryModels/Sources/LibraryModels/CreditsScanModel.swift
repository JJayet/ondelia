import Foundation
import SwiftData

/// That an audiobook was scanned for credits, and by which detector.
///
/// Synced with the spans the scan found, so a second device holding the same audio does not
/// scan it again. Keyed by the audiobook's id, for the reason on `CreditsSpanModel`.
/// CloudKit-compatible: defaults on all.
@Model
public final class CreditsScanModel {
    #Index<CreditsScanModel>([\.audiobookID])

    public var audiobookID: UUID = UUID()
    public var detectorVersion: Int = 0
    /// The language the audio was recognised in, as a locale identifier.
    public var language: String?
    public var scannedAt: Date = Date()

    public init(audiobookID: UUID, detectorVersion: Int, language: String?) {
        self.audiobookID = audiobookID
        self.detectorVersion = detectorVersion
        self.language = language
    }
}
