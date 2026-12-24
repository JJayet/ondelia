import Foundation
import SwiftData

/// A Hardcover read that a Finish closed. The next listen of that audiobook opens a new read
/// rather than moving this one, so each read-through keeps its own progress and dates.
///
/// Keyed by the audiobook's id; `AudiobookManager` deletes these with the audiobook.
/// CloudKit-compatible: defaults on all.
@Model
public final class HardcoverClosedReadModel {
    #Index<HardcoverClosedReadModel>([\.audiobookID])

    public var audiobookID: UUID = UUID()
    public var readID: Int = 0

    public init(audiobookID: UUID, readID: Int) {
        self.audiobookID = audiobookID
        self.readID = readID
    }
}
