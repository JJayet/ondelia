import Foundation
import SwiftData

/// Which AudiobookShelf item a library book was downloaded from.
///
/// Keyed by the book's id rather than related to it, for the reason on `TranscriptWindowModel`.
/// `AudiobookManager` deletes a book's links with the book. CloudKit-compatible: defaults on all.
@Model
public final class AudiobookShelfLinkModel {
    #Index<AudiobookShelfLinkModel>([\.audiobookID], [\.itemID])

    public var audiobookID: UUID = UUID()
    public var itemID: String = ""

    public init(audiobookID: UUID, itemID: String) {
        self.audiobookID = audiobookID
        self.itemID = itemID
    }
}
