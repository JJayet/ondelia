import Foundation
import SwiftData

/// A name the transcript misheard in one audiobook, and how it is written.
///
/// Applied to that audiobook's chapter notes, those to come included. CloudKit-compatible: defaults
/// on all.
@Model
public final class NameFixModel {
    #Index<NameFixModel>([\.audiobookID])

    public var audiobookID: UUID = UUID()
    public var heard: String = ""
    public var written: String = ""
    public var fixedAt: Date = Date()

    public init(audiobookID: UUID, heard: String, written: String) {
        self.audiobookID = audiobookID
        self.heard = heard
        self.written = written
    }
}
