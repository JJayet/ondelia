import Foundation
import SwiftData

/// That an audiobook was scanned for credits, and by which detector.
///
/// Synced with the spans the scan found, so a second device holding the same audio does not
/// scan it again. Keyed by the audiobook's id, for the reason on `CreditsSpanModel`.
/// CloudKit-compatible: defaults on all.
@Model
final class CreditsScanModel {
    #Index<CreditsScanModel>([\.audiobookID])

    var audiobookID: UUID = UUID()
    var detectorVersion: Int = 0
    /// The language the audio was recognised in, as a locale identifier.
    var language: String?
    var scannedAt: Date = Date()

    init(audiobookID: UUID, detectorVersion: Int, language: String?) {
        self.audiobookID = audiobookID
        self.detectorVersion = detectorVersion
        self.language = language
    }
}
